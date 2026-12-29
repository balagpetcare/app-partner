/// C07 — the companies: invitations, links that are live, and companies open to an application.
///
/// Accepting an invitation is what lets a company see a technician's numbers, so what it will see is written out before
/// the button, not after. Ending a link asks for a reason because the company is told it.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianCompaniesPage extends StatefulWidget {
  const TechnicianCompaniesPage({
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
  State<TechnicianCompaniesPage> createState() => _TechnicianCompaniesPageState();
}

class _TechnicianCompaniesPageState extends State<TechnicianCompaniesPage> {
  List<SemenCompanyLink> _links = const [];
  List<JoinableCompany> _joinable = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  String t(String bn, String en) => widget.english ? en : bn;

  String _name(SemenCompanyLink link) =>
      widget.english ? link.organizationNameEn : link.organizationNameBn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final links = await widget.api.company.links();
      var joinable = const <JoinableCompany>[];
      try {
        joinable = await widget.api.company.joinableCompanies();
      } catch (_) {
        // A technician with no companies open to applications sees the links it already has, nothing more.
      }
      if (!mounted) return;
      setState(() {
        _links = links.items;
        _joinable = joinable.where((company) => company.canApply).toList();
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

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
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

  Future<void> _endLink(SemenCompanyLink link) async {
    final controller = TextEditingController();
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Padding(
        padding: EdgeInsets.fromLTRB(
          TelemedTokens.spaceLG,
          TelemedTokens.spaceSM,
          TelemedTokens.spaceLG,
          MediaQuery.viewInsetsOf(context).bottom + TelemedTokens.spaceLG,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t('লিংক বন্ধ করবেন?', 'End this link?'),
              style: TechnicianText.section.copyWith(color: Theme.of(context).colorScheme.onSurface),
            ),
            const SizedBox(height: TelemedTokens.spaceXS),
            TechnicianNotice(
              text: t(
                '${_name(link)} এই কারণটি দেখতে পাবে। নতুন ডেলিভারি আসবে না।',
                '${_name(link)} will see this reason. No new deliveries will come.',
              ),
              tone: NoticeTone.warning,
            ),
            const SizedBox(height: TelemedTokens.spaceMD),
            TextField(
              controller: controller,
              maxLines: 3,
              maxLength: 300,
              autofocus: true,
              style: TechnicianText.form,
              decoration: InputDecoration(
                labelText: t('কারণ', 'Reason'),
                border: const OutlineInputBorder(),
              ),
            ),
            TechnicianDangerButton(
              label: t('লিংক বন্ধ করুন', 'End the link'),
              onPressed: () {
                final text = controller.text.trim();
                if (text.length < 3) return;
                Navigator.of(context).pop(text);
              },
            ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    await _run(() => widget.api.company.endLink(link.linkId, reason));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invitations = _links.where((link) => link.isInvitation).toList();
    final active = _links.where((link) => link.isActive).toList();
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('সিমেন কোম্পানি', 'Semen companies'),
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
            else ...[
              if (invitations.isNotEmpty) ...[
                TechnicianSectionTitle(t('আমন্ত্রণ', 'Invitations')),
                for (final link in invitations)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                    child: TechnicianCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _name(link),
                            style: TechnicianText.form.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            widget.format.date(TechnicianFormat.parse(link.invitedAt)),
                            style: TechnicianText.helper.copyWith(color: theme.hintColor),
                          ),
                          if (link.visibility.isNotEmpty) ...[
                            const SizedBox(height: TelemedTokens.spaceSM),
                            TechnicianNotice(
                              text: t(
                                'গ্রহণ করলে কোম্পানি দেখতে পাবে: ${link.visibility.join(', ')}',
                                'If you accept, the company sees: ${link.visibility.join(', ')}',
                              ),
                              tone: NoticeTone.info,
                              icon: Icons.visibility_outlined,
                            ),
                          ],
                          const SizedBox(height: TelemedTokens.spaceMD),
                          Row(
                            children: [
                              Expanded(
                                child: TechnicianSecondaryButton(
                                  label: t('না', 'Not now'),
                                  busy: _busy,
                                  onPressed: () => _run(
                                    () => widget.api.company.respond(link.linkId, accept: false),
                                  ),
                                ),
                              ),
                              const SizedBox(width: TelemedTokens.spaceMD),
                              Expanded(
                                flex: 2,
                                child: TechnicianPrimaryButton(
                                  label: t('গ্রহণ করুন', 'Accept'),
                                  busy: _busy,
                                  onPressed: () => _run(
                                    () => widget.api.company.respond(link.linkId, accept: true),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: TelemedTokens.spaceMD),
              ],
              TechnicianSectionTitle(t('চালু লিংক', 'Active links')),
              if (active.isEmpty)
                Text(
                  t('এখনো কোনো কোম্পানির সঙ্গে লিংক নেই।', 'No company link yet.'),
                  style: TechnicianText.body.copyWith(color: theme.hintColor),
                )
              else
                for (final link in active)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                    child: TechnicianCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _name(link),
                                  style: TechnicianText.form.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              TechnicianStatusChip(
                                label: t('চালু', 'Active'),
                                tone: ChipTone.success,
                              ),
                            ],
                          ),
                          if (link.internalCode != null)
                            Text(
                              t('আইডি ${link.internalCode}', 'ID ${link.internalCode}'),
                              style: TechnicianText.helper.copyWith(color: theme.hintColor),
                            ),
                          const SizedBox(height: TelemedTokens.spaceSM),
                          TechnicianDangerButton(
                            label: t('লিংক বন্ধ করুন', 'End the link'),
                            onPressed: _busy ? null : () => _endLink(link),
                          ),
                        ],
                      ),
                    ),
                  ),
              if (_joinable.isNotEmpty) ...[
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianSectionTitle(t('আবেদন করা যায়', 'Open for applications')),
                for (final company in _joinable)
                  Padding(
                    padding: const EdgeInsets.only(bottom: TelemedTokens.spaceSM),
                    child: TechnicianCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            widget.english ? company.nameEn : company.nameBn,
                            style: TechnicianText.form.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          if (company.address != null)
                            Text(
                              company.address!,
                              style: TechnicianText.helper.copyWith(color: theme.hintColor),
                            ),
                          const SizedBox(height: TelemedTokens.spaceSM),
                          TechnicianSecondaryButton(
                            label: t('আবেদন করুন', 'Apply'),
                            busy: _busy,
                            onPressed: () => _run(
                              () => widget.api.company.applyToCompany(company.organizationId),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
