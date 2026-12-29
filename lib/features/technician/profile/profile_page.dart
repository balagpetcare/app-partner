/// E05 — the profile hub: who the technician is, and every screen that changes it.
///
/// Each row counts what the server actually holds. A row whose count is unknown shows no number rather than a zero, and
/// a row whose destination does not exist in this app is not drawn: a button that leads nowhere is worse than a missing
/// one. Help is reachable — `/api/mobile/support/help` is unguarded — while the support-ticket routes belong to the
/// customer app and refuse this role, and no role has a change-password route, so those rows are absent, not broken.
library;

import 'package:material_ui/material_ui.dart';

import '../../packages/partner_package_page.dart';
import '../../packages/partner_traffic_page.dart';
import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../earnings/earnings_page.dart';
import '../earnings/monthly_fee_page.dart';
import '../services/services_page.dart';
import '../stock/companies_page.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'area_page.dart';
import 'hours_page.dart';
import 'support_page.dart';

class TechnicianProfilePage extends StatefulWidget {
  const TechnicianProfilePage({
    super.key,
    required this.api,
    required this.summary,
    required this.english,
    this.onSignOut,
    this.onOpenDocuments,
    this.onChangeLanguage,
    this.onOpenTab,
  });

  final TechnicianApi api;
  final Json summary;
  final bool english;
  final Future<void> Function()? onSignOut;
  final VoidCallback? onOpenDocuments;
  final VoidCallback? onChangeLanguage;
  final void Function(int index)? onOpenTab;

  @override
  State<TechnicianProfilePage> createState() => _TechnicianProfilePageState();
}

class _TechnicianProfilePageState extends State<TechnicianProfilePage> {
  TechnicianDashboard? _dashboard;
  int? _companyLinks;
  int? _invites;
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  late final TechnicianFormat _format = TechnicianFormat(english: widget.english);
  late final TechnicianErrors _errors = TechnicianErrors(english: widget.english);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final dashboard = await widget.api.dashboard();
      var links = 0;
      var invites = 0;
      try {
        final page = await widget.api.company.links();
        links = page.items.length;
        invites = page.items.where((link) => link.status == 'PENDING').length;
      } catch (_) {
        // The company count is a caption, not the screen: losing it leaves the row without a number.
        links = -1;
        invites = -1;
      }
      if (!mounted) return;
      setState(() {
        _dashboard = dashboard;
        _companyLinks = links < 0 ? null : links;
        _invites = invites < 0 ? null : invites;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _errors.of(error).text(widget.english);
        _loading = false;
      });
    }
  }

  List<Json> get _coverage => rowsOf(mapOf(widget.summary['profile'])['divisionCoverageAreas']);

  List<Json> get _services => rowsOf(widget.summary['activeServices']);

  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dashboard = _dashboard;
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
              Text(
                t('প্রোফাইল', 'Profile'),
                style: TechnicianText.screenTitle.copyWith(color: theme.colorScheme.onSurface),
              ),
              const SizedBox(height: TelemedTokens.spaceMD),
              if (_loading)
                const TechnicianLoadingList(rows: 4)
              else if (_error != null)
                TechnicianErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                )
              else if (dashboard == null)
                TechnicianEmpty(
                  title: t('প্রোফাইল পাওয়া যায়নি', 'Profile not found'),
                  icon: Icons.person_outline,
                )
              else ...[
                _identityCard(theme, dashboard),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('আমার কাজ', 'My work')),
                _rows(theme, [
                  (
                    Icons.grass_outlined,
                    t('প্রজনন সেবা ও দাম', 'Breeding services and prices'),
                    _serviceCaption(),
                    () => _open(
                      TechnicianServicesPage(
                        api: widget.api,
                        format: _format,
                        errors: _errors,
                        english: widget.english,
                      ),
                    ),
                  ),
                  (
                    Icons.place_outlined,
                    t('সেবা এলাকা', 'Service area'),
                    _coverage.isEmpty
                        ? t('এখনো বাছা হয়নি', 'Not chosen yet')
                        : t(
                            '${_format.digits('${_coverage.length}')}টি এলাকা',
                            '${_coverage.length} areas',
                          ),
                    () => _open(
                      TechnicianAreaPage(
                        api: widget.api,
                        format: _format,
                        errors: _errors,
                        english: widget.english,
                      ),
                    ),
                  ),
                  (
                    Icons.schedule_outlined,
                    t('সময় ও কর্তব্য', 'Hours and duties'),
                    dashboard.acceptsEmergency
                        ? t('জরুরি ডাক চালু', 'Emergency calls on')
                        : t('জরুরি ডাক বন্ধ', 'Emergency calls off'),
                    () => _open(
                      TechnicianHoursPage(
                        api: widget.api,
                        format: _format,
                        errors: _errors,
                        english: widget.english,
                      ),
                    ),
                  ),
                  (
                    Icons.inventory_2_outlined,
                    t('কোম্পানি', 'Companies'),
                    _companyCaption(),
                    () => _open(
                      TechnicianCompaniesPage(
                        api: widget.api,
                        format: _format,
                        errors: _errors,
                        english: widget.english,
                      ),
                    ),
                  ),
                ]),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('টাকা', 'Money')),
                _rows(theme, [
                  (
                    Icons.payments_outlined,
                    t('আয়', 'Earnings'),
                    dashboard.aiEarnings == null
                        ? t('তথ্য নেই', 'No data')
                        : t(
                            'এই মাসে ${_format.taka(dashboard.aiEarnings!.monthCashReceivedBdt)}',
                            '${_format.taka(dashboard.aiEarnings!.monthCashReceivedBdt)} this month',
                          ),
                    () => _open(
                      TechnicianEarningsPage(
                        api: widget.api,
                        format: _format,
                        errors: _errors,
                        english: widget.english,
                      ),
                    ),
                  ),
                  (
                    Icons.receipt_long_outlined,
                    t('মাসিক ফি', 'Monthly fee'),
                    dashboard.aiEarnings == null
                        ? t('তথ্য নেই', 'No data')
                        : dashboard.aiEarnings!.waiverReached
                        ? t('এই মাসের ফি মওকুফ', 'This month is waived')
                        : t(
                            'আর ${_format.digits('${dashboard.aiEarnings!.waiverRemaining}')}টি সেবায় মওকুফ',
                            '${dashboard.aiEarnings!.waiverRemaining} more services to waive it',
                          ),
                    () => _open(
                      TechnicianMonthlyFeePage(
                        api: widget.api,
                        format: _format,
                        errors: _errors,
                        english: widget.english,
                        seed: dashboard.aiEarnings,
                      ),
                    ),
                  ),
                  (
                    Icons.workspace_premium_outlined,
                    t('বিল ও পেমেন্ট', 'Bills and payment'),
                    t('মাসিক বিল দেখুন ও পরিশোধ করুন', 'See and pay your monthly bills'),
                    () => PartnerPackagePage.open(context, api: widget.api.partner, english: widget.english),
                  ),
                  (
                    Icons.insights_outlined,
                    t('ভিজিটর ও অনুরোধ', 'Visitors and requests'),
                    t('কতজন দেখেছেন, কোন এলাকা থেকে', 'Who viewed you, and from where'),
                    () => PartnerTrafficPage.open(context, api: widget.api.partner, english: widget.english),
                  ),
                ]),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('সাহায্য ও সেটিংস', 'Help and settings')),
                _rows(theme, [
                  (
                    Icons.help_outline,
                    t('সাহায্য', 'Help'),
                    t('ইমেইলে যোগাযোগ', 'Reach us by email'),
                    () => _open(
                      TechnicianSupportPage(api: widget.api, english: widget.english),
                    ),
                  ),
                  if (widget.onOpenDocuments != null)
                    (
                      Icons.description_outlined,
                      t('পরিচয় ও সনদ', 'Identity and papers'),
                      _documentsCaption(dashboard),
                      () => widget.onOpenDocuments!.call(),
                    ),
                  if (widget.onChangeLanguage != null)
                    (
                      Icons.translate_outlined,
                      t('ভাষা', 'Language'),
                      widget.english ? t('ইংরেজি', 'English') : t('বাংলা', 'Bengali'),
                      () => widget.onChangeLanguage!.call(),
                    ),
                ]),
                if (widget.onSignOut != null) ...[
                  const SizedBox(height: TelemedTokens.spaceLG),
                  SizedBox(
                    height: 52,
                    child: OutlinedButton(
                      onPressed: _confirmSignOut,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: theme.colorScheme.error,
                        side: BorderSide(color: theme.colorScheme.error.withValues(alpha: 0.4)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      child: Text(
                        t('লগআউট', 'Sign out'),
                        style: TechnicianText.form.copyWith(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  String? _serviceCaption() {
    final services = _services;
    if (services.isEmpty) return t('এখনো কোনো সেবা নেই', 'No service yet');
    final on = services.where((service) => service['isAvailable'] == true).length;
    return t(
      '${_format.digits('${services.length}')}টি সেবা, ${_format.digits('$on')}টি চালু',
      '${services.length} services, $on on',
    );
  }

  String? _companyCaption() {
    final links = _companyLinks;
    if (links == null) return null;
    if (links == 0) return t('কোনো কোম্পানি সংযুক্ত নেই', 'No company linked');
    final invites = _invites ?? 0;
    return t(
      '${_format.digits('$links')}টি সংযুক্ত${invites > 0 ? ', ${_format.digits('$invites')}টি আমন্ত্রণ' : ''}',
      '$links linked${invites > 0 ? ', $invites pending' : ''}',
    );
  }

  String? _documentsCaption(TechnicianDashboard dashboard) {
    final documents = rowsOf(mapOf(widget.summary['profile'])['documents']);
    if (documents.isEmpty) return t('এখনো দেওয়া হয়নি', 'Not submitted yet');
    final pending = documents.where((document) {
      final status = '${document['reviewStatus'] ?? ''}'.toUpperCase();
      return status == 'PENDING' || status == 'UNDER_REVIEW';
    }).length;
    final rejected = documents.where((document) {
      final status = '${document['reviewStatus'] ?? ''}'.toUpperCase();
      return status == 'REJECTED';
    }).length;
    if (rejected > 0) {
      return t(
        '${_format.digits('$rejected')}টি সনদ সংশোধন করতে হবে',
        '$rejected paper needs a fix',
      );
    }
    if (pending > 0) {
      return t('${_format.digits('$pending')}টি যাচাই চলছে', '$pending under review');
    }
    return t('সব যাচাই হয়েছে', 'All verified');
  }

  Widget _identityCard(ThemeData theme, TechnicianDashboard dashboard) {
    final profile = mapOf(widget.summary['profile']);
    final name = dashboard.displayName ?? textOf(profile['displayName']);
    final photo = textOf(profile['photoUrl']);
    final verified =
        dashboard.providerStatus == 'ACTIVE' || dashboard.profileStatus == 'PUBLISHED';
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 64,
                height: 64,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: photo == null
                    ? Center(
                        child: Text(
                          t('ছবি', 'Photo'),
                          style: TechnicianText.helper.copyWith(color: theme.colorScheme.primary),
                        ),
                      )
                    : Image.network(
                        photo,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Center(
                          child: Icon(Icons.person_outline, color: theme.colorScheme.primary),
                        ),
                      ),
              ),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name ?? t('নাম দেওয়া হয়নি', 'No name given'),
                      style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
                    ),
                    Text(
                      t('প্রজনন কর্মী', 'Breeding technician'),
                      style: TechnicianText.helper.copyWith(color: theme.hintColor),
                    ),
                    const SizedBox(height: TelemedTokens.spaceXS),
                    Wrap(
                      spacing: TelemedTokens.spaceXS,
                      runSpacing: 6,
                      children: [
                        if (verified)
                          TechnicianStatusChip(
                            label: t('যাচাইকৃত', 'Verified'),
                            tone: ChipTone.success,
                            icon: Icons.verified_outlined,
                          ),
                        if (dashboard.ratingCount > 0 && dashboard.ratingAverage != null)
                          TechnicianStatusChip(
                            label: t(
                              'রেটিং ${_format.number(dashboard.ratingAverage!, decimals: 1)} '
                                  '(${_format.digits('${dashboard.ratingCount}')})',
                              'Rating ${dashboard.ratingAverage!.toStringAsFixed(1)} '
                                  '(${dashboard.ratingCount})',
                            ),
                            tone: ChipTone.info,
                            icon: Icons.star_outline,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (widget.onOpenDocuments != null) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianSecondaryButton(
              label: t('প্রোফাইল সম্পাদনা', 'Edit profile'),
              onPressed: widget.onOpenDocuments,
            ),
          ],
          if (dashboard.correctionNote != null) ...[
            const SizedBox(height: TelemedTokens.spaceMD),
            TechnicianNotice(
              text: dashboard.correctionNote!,
              tone: NoticeTone.warning,
              icon: Icons.edit_note_outlined,
            ),
          ],
        ],
      ),
    );
  }

  Widget _rows(
    ThemeData theme,
    List<(IconData, String, String?, VoidCallback)> rows,
  ) {
    if (rows.isEmpty) return const SizedBox.shrink();
    return TechnicianCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) Divider(height: 1, color: theme.dividerColor),
            InkWell(
              onTap: rows[i].$4,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TelemedTokens.spaceMD,
                  vertical: TelemedTokens.spaceMD,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(rows[i].$1, size: 20, color: theme.colorScheme.primary),
                    ),
                    const SizedBox(width: TelemedTokens.spaceMD),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            rows[i].$2,
                            style: TechnicianText.form.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          if (rows[i].$3 != null)
                            Text(
                              rows[i].$3!,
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
        ],
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('লগআউট করবেন?', 'Sign out?')),
        content: Text(
          t(
            'আবার ঢুকতে ইমেইল ও পাসওয়ার্ড লাগবে।',
            'You will need your email and password to get back in.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t('থাক', 'Stay')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t('লগআউট', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await widget.onSignOut?.call();
  }
}
