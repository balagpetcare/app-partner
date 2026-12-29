import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'semen_company_api.dart';

/// The technician's side of the semen company portal: invitations, deliveries and the company-issued shelf.
///
/// Three tabs, one screen. Nothing here decides who may see what — the server scopes every call by the bearer
/// token — so the page only renders what came back and posts confirmations against the ids it was given.
class SemenCompanyPage extends StatefulWidget {
  const SemenCompanyPage({
    super.key,
    required this.api,
    required this.english,
  });

  final PartnerApi api;
  final bool english;

  @override
  State<SemenCompanyPage> createState() => _SemenCompanyPageState();
}

class _SemenCompanyPageState extends State<SemenCompanyPage> {
  late final SemenCompanyApi _client = SemenCompanyApi(widget.api);

  List<SemenCompanyLink> links = const [];
  List<SemenCompanyIssue> issues = const [];
  List<SemenStockLot> lots = const [];
  List<SemenBullBatch> catalog = const [];
  List<JoinableCompany> joinable = const [];
  int pendingLinks = 0, pendingIssues = 0, totalOnHand = 0;
  bool loading = true;
  bool joinLoading = false;
  String? error;
  String? joinError;
  final TextEditingController _search = TextEditingController();

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final results = await Future.wait([
        _client.links(),
        _client.issues(),
        _client.stock(),
        _client.catalog(),
        _client.joinableCompanies(q: _search.text),
      ]);
      final linkResult = results[0] as ({List<SemenCompanyLink> items, int pending});
      final issueResult = results[1] as ({List<SemenCompanyIssue> items, int pending});
      final stockResult = results[2] as ({List<SemenStockLot> items, int totalOnHand});
      final batchResult = results[3] as List<SemenBullBatch>;
      final joinableResult = results[4] as List<JoinableCompany>;
      if (!mounted) return;
      setState(() {
        links = linkResult.items;
        pendingLinks = linkResult.pending;
        issues = issueResult.items;
        pendingIssues = issueResult.pending;
        lots = stockResult.items;
        totalOnHand = stockResult.totalOnHand;
        catalog = batchResult;
        joinable = joinableResult;
        joinError = null;
      });
    } on ApiFailure catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'সেবা কোম্পানির তথ্য আনা যায়নি।',
            'Could not load company data.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Only the join lane is refetched while searching: the other four lists do not depend on the query.
  Future<void> searchCompanies() async {
    if (mounted) {
      setState(() {
        joinLoading = true;
        joinError = null;
      });
    }
    try {
      final rows = await _client.joinableCompanies(q: _search.text);
      if (mounted) setState(() => joinable = rows);
    } on ApiFailure catch (e) {
      if (mounted) setState(() => joinError = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => joinError = t(
            'কোম্পানির তালিকা আনা যায়নি।',
            'Could not load the company list.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => joinLoading = false);
    }
  }

  void _report(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _act(Future<void> Function() action, String done) async {
    try {
      await action();
      _report(done);
      await load();
    } on ApiFailure catch (e) {
      _report(e.message);
    }
  }

  String _status(String status) => switch (status) {
    'REQUESTED' => t('আবেদন জমা', 'Applied'),
    'INVITED' => t('আমন্ত্রণ', 'Invited'),
    'ACTIVE' => t('সক্রিয়', 'Active'),
    'ENDED' => t('বন্ধ', 'Ended'),
    'IN_TRANSIT' => t('পথে', 'In transit'),
    'CONFIRMED' => t('গৃহীত', 'Received'),
    'DISPUTED' => t('অমিল জানানো', 'Disputed'),
    'CANCELLED' => t('বাতিল', 'Cancelled'),
    _ => status,
  };

  String _company(SemenCompanyLink link) =>
      widget.english ? link.organizationNameEn : link.organizationNameBn;

  String? _companyOfLot(SemenStockLot lot) {
    final name = widget.english ? lot.companyNameEn : lot.companyNameBn;
    return name == null || name.isEmpty ? null : name;
  }

  String _date(String value) {
    if (value.length < 10) return value;
    final parts = value.substring(0, 10).split('-');
    return parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : value;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('সেবা কোম্পানি', 'Semen companies')),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                text: pendingLinks > 0
                    ? t('আমন্ত্রণ ($pendingLinks)', 'Invitations ($pendingLinks)')
                    : t('আমন্ত্রণ', 'Invitations'),
              ),
              Tab(
                text: pendingIssues > 0
                    ? t('ডেলিভারি ($pendingIssues)', 'Deliveries ($pendingIssues)')
                    : t('ডেলিভারি', 'Deliveries'),
              ),
              Tab(text: t('স্টক', 'Stock')),
              Tab(text: t('ষাঁড় ও ব্যাচ', 'Bulls and batches')),
              Tab(text: t('কোম্পানি খুঁজুন', 'Find a company')),
            ],
          ),
        ),
        body: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  if (loading) const LinearProgressIndicator(),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _scroll(
                          children: [
                            if (error != null) _errorTile(theme),
                            ..._invitationCards(theme),
                          ],
                        ),
                        _scroll(
                          children: [
                            if (error != null) _errorTile(theme),
                            ..._deliveryCards(theme),
                          ],
                        ),
                        _scroll(
                          children: [
                            if (error != null) _errorTile(theme),
                            ..._stockCards(theme),
                          ],
                        ),
                        _scroll(
                          children: [
                            if (error != null) _errorTile(theme),
                            ..._catalogCards(theme),
                          ],
                        ),
                        _scroll(
                          children: [
                            if (joinError != null) _errorTile(theme),
                            ..._joinCards(theme),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _scroll({required List<Widget> children}) => RefreshIndicator(
    onRefresh: load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: children,
    ),
  );

  Widget _errorTile(ThemeData theme) => Card(
    color: theme.colorScheme.errorContainer,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(error!, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: load,
              child: Text(t('আবার চেষ্টা করুন', 'Retry')),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _empty(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );

  // ── invitations ──────────────────────────────────────────────────────────────────────────────────────

  List<Widget> _invitationCards(ThemeData theme) {
    final visible = [
      for (final link in links)
        if (link.status != 'ENDED') link,
    ];
    visible.sort((a, b) {
      if (a.isInvitation != b.isInvitation) return a.isInvitation ? -1 : 1;
      return b.invitedAt.compareTo(a.invitedAt);
    });
    if (visible.isEmpty) {
      return [
        _empty(
          t(
            'এখনো কোনো সেবা কোম্পানি আপনাকে আমন্ত্রণ পাঠায়নি।',
            'No semen company has invited you yet.',
          ),
        ),
      ];
    }
    return [
      for (final link in visible)
        Card(
          color: link.isInvitation
              ? theme.colorScheme.primaryContainer
              : theme.colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_company(link), style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  '${_status(link.status)} · ${_date(link.invitedAt)}'
                  '${link.internalCode == null ? '' : ' · ${link.internalCode}'}',
                  style: theme.textTheme.bodySmall,
                ),
                if (link.visibility.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    t('তারা যা দেখতে পাবে', 'What they will see'),
                    style: theme.textTheme.labelLarge,
                  ),
                  for (final line in link.visibility)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('• $line', style: theme.textTheme.bodySmall),
                    ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (link.isInvitation) ...[
                      FilledButton(
                        onPressed: () => _act(
                          () => _client.respond(link.linkId, accept: true),
                          t('কোম্পানির সাথে যুক্ত হয়েছেন।', 'You joined the company.'),
                        ),
                        child: Text(t('গ্রহণ করুন', 'Accept')),
                      ),
                      OutlinedButton(
                        onPressed: () => _act(
                          () => _client.respond(link.linkId, accept: false),
                          t('আমন্ত্রণ প্রত্যাখ্যান করেছেন।', 'Invitation declined.'),
                        ),
                        child: Text(t('প্রত্যাখ্যান', 'Decline')),
                      ),
                    ],
                    if (link.isActive)
                      OutlinedButton(
                        onPressed: () => _endLink(link),
                        child: Text(t('লিংক বন্ধ করুন', 'End link')),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> _endLink(SemenCompanyLink link) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: t('লিংক বন্ধ করার কারণ', 'Why end this link'),
        hint: t('কমপক্ষে ১০ অক্ষর', 'At least 10 characters'),
        english: widget.english,
      ),
    );
    if (reason == null) return;
    await _act(
      () => _client.endLink(link.linkId, reason),
      t('লিংক বন্ধ হয়েছে।', 'Link ended.'),
    );
  }

  // ── deliveries ───────────────────────────────────────────────────────────────────────────────────────

  List<Widget> _deliveryCards(ThemeData theme) {
    if (issues.isEmpty) {
      return [
        _empty(
          t(
            'এখনো কোনো ডেলিভারি আসেনি।',
            'No delivery has been issued to you yet.',
          ),
        ),
      ];
    }
    return [
      for (final issue in issues)
        Card(
          color: issue.inTransit
              ? theme.colorScheme.secondaryContainer
              : theme.colorScheme.surfaceContainerLow,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('ব্যাচ ${issue.batchNo}', 'Batch ${issue.batchNo}'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    _status(issue.status),
                    _date(issue.issuedAt),
                    if (issue.bullCode != null) t('ষাঁড় ${issue.bullCode}', 'Bull ${issue.bullCode}'),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Text(
                  issue.quantityConfirmed == null
                      ? t(
                          'পাঠানো হয়েছে ${issue.quantityIssued} স্ট্র',
                          '${issue.quantityIssued} straws issued',
                        )
                      : t(
                          'পাঠানো ${issue.quantityIssued} · নিশ্চিত ${issue.quantityConfirmed} স্ট্র',
                          'Issued ${issue.quantityIssued} · confirmed ${issue.quantityConfirmed} straws',
                        ),
                  style: theme.textTheme.bodyMedium,
                ),
                if (issue.disputeReason != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    t('কারণ: ${issue.disputeReason}', 'Reason: ${issue.disputeReason}'),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (issue.inTransit) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton(
                      onPressed: () => _confirm(issue),
                      child: Text(t('বুঝে নিন', 'Confirm receipt')),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> _confirm(SemenCompanyIssue issue) async {
    final result = await showModalBottomSheet<_Confirmation>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ConfirmSheet(issue: issue, english: widget.english),
    );
    if (result == null) return;
    await _act(() async {
      await _client.confirmIssue(
        issue.issueId,
        quantityConfirmed: result.quantity,
        disputeReason: result.reason,
      );
    }, t('ডেলিভারি নিশ্চিত হয়েছে।', 'Delivery confirmed.'));
  }

  // ── stock ────────────────────────────────────────────────────────────────────────────────��───────────

  List<Widget> _stockCards(ThemeData theme) {
    if (lots.isEmpty) {
      return [
        _empty(
          t(
            'কোম্পানির পাঠানো কোনো স্ট্র এখন আপনার কাছে নেই।',
            'You are not holding any company-issued straws.',
          ),
        ),
      ];
    }
    return [
      Card(
        color: theme.colorScheme.primaryContainer,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('হাতে আছে', 'On hand'), style: theme.textTheme.titleMedium),
              Text('$totalOnHand', style: theme.textTheme.headlineSmall),
              Text(
                t('স্ট্র, সব কোম্পানি মিলিয়ে', 'straws across all companies'),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 8),
      for (final lot in lots)
        Card(
          child: Column(
            children: [
              ListTile(
                title: Text(
                  '${lot.batchNo ?? '—'}${lot.bullCode == null ? '' : ' · ${lot.bullCode}'}',
                ),
                subtitle: Text(
                  [
                    if (_companyOfLot(lot) != null) _companyOfLot(lot)!,
                    t('হাতে ${lot.onHand} · সংরক্ষিত ${lot.reserved} · ব্যবহৃত ${lot.used}',
                        'on hand ${lot.onHand} · reserved ${lot.reserved} · used ${lot.used}'),
                    if (lot.expiresOn != null) t('মেয়াদ ${_date(lot.expiresOn!)}', 'expires ${_date(lot.expiresOn!)}'),
                  ].join('\n'),
                ),
                isThreeLine: true,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: lot.onHand <= 0 ? null : () => _useStraws(lot),
                    child: Text(t('স্ট্র ব্যবহার করুন', 'Use straws')),
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  // ── approved bulls and batches ───────────────────────────────────────────────────────────────────────

  List<Widget> _catalogCards(ThemeData theme) {
    if (catalog.isEmpty) {
      return [
        _empty(
          t(
            'কোনো অনুমোদিত ব্যাচ পাওয়া যায়নি।',
            'No approved batch is available yet.',
          ),
        ),
      ];
    }
    return [
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(
          t(
            'সেবার সময় ষাঁড় ও ব্যাচ এই তালিকা থেকেই বেছে নিন।',
            'Pick the bull and batch for a service from this list.',
          ),
          style: theme.textTheme.bodySmall,
        ),
      ),
      for (final batch in catalog)
        Card(
          child: ListTile(
            leading: const Icon(Icons.science_outlined),
            title: Text(
              '${batch.bullCode ?? t('ষাঁড় নেই', 'No bull')} · ${batch.batchNo}',
            ),
            subtitle: Text(
              [
                if (batch.bullName != null && batch.bullName!.isNotEmpty) batch.bullName!,
                if (batch.providerName.isNotEmpty) batch.providerName,
                if (batch.expiresOn != null)
                  t('মেয়াদ ${_date(batch.expiresOn!)}', 'expires ${_date(batch.expiresOn!)}'),
              ].join(' · '),
            ),
          ),
        ),
    ];
  }

  // ── joining a company ─────────────────────────────────────────────────────────────────────────────────

  /// What the technician sees for a company they have no relationship with yet.
  String _joinState(JoinableCompany company) =>
      company.linkState == 'NONE' ? t('আবেদন করা যায়', 'Open to apply') : _status(company.linkState);

  List<Widget> _joinCards(ThemeData theme) {
    return [
      Text(
        t(
          'আপনি যে কোম্পানির হয়ে কাজ করতে চান, সেখানে আবেদন করুন। কোম্পানি অনুমোদন করলে তারাই আপনাকে স্ট্র পাঠাতে পারবে।',
          'Apply to a company you want to work for. Once it approves, that company can issue straws to you.',
        ),
        style: theme.textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _search,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => searchCompanies(),
        decoration: InputDecoration(
          labelText: t('কোম্পানির নাম', 'Company name'),
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: t('খুঁজুন', 'Search'),
            icon: const Icon(Icons.search),
            onPressed: searchCompanies,
          ),
        ),
      ),
      if (joinLoading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: LinearProgressIndicator(),
        )
      else
        const SizedBox(height: 12),
      if (!joinLoading && joinable.isEmpty)
        _empty(
          t(
            'এই নামে কোনো সেবা কোম্পানি পাওয়া যায়নি।',
            'No semen company matches that name.',
          ),
        ),
      for (final company in joinable)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.english ? company.nameEn : company.nameBn,
                  style: theme.textTheme.titleMedium,
                ),
                if ((company.shortName ?? '').isNotEmpty ||
                    (company.address ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    [
                      if ((company.shortName ?? '').isNotEmpty) company.shortName!,
                      if ((company.address ?? '').isNotEmpty) company.address!,
                    ].join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      label: Text(_joinState(company)),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (company.canApply)
                      FilledButton(
                        onPressed: () => _applyToCompany(company),
                        child: Text(t('আবেদন করুন', 'Apply')),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
  }

  Future<void> _applyToCompany(JoinableCompany company) async {
    final application = await showModalBottomSheet<_Application>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ApplySheet(
        name: widget.english ? company.nameEn : company.nameBn,
        english: widget.english,
      ),
    );
    if (application == null) return;
    await _act(
      () => _client.applyToCompany(
        company.organizationId,
        note: application.note,
      ),
      t(
        'আবেদন পাঠানো হয়েছে। কোম্পানি অনুমোদন করলে আপনি এই তালিকায় দেখতে পাবেন।',
        'Application sent. You will see the company here once it approves.',
      ),
    );
  }

  Future<void> _useStraws(SemenStockLot lot) async {
    final result = await showModalBottomSheet<_Usage>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _UseSheet(lot: lot, english: widget.english),
    );
    if (result == null) return;
    await _act(
      () async {
        await _client.useStraws(
          lot.lotId,
          quantity: result.quantity,
          reason: result.reason,
        );
      },
      t('স্ট্র ব্যবহার লিপিবদ্ধ হয়েছে।', 'Straw usage recorded.'),
    );
  }
}

class _Application {
  const _Application(this.note);
  final String note;
}

/// The short note the technician sends with an application: area, experience, why this company.
class _ApplySheet extends StatefulWidget {
  const _ApplySheet({required this.name, required this.english});

  final String name;
  final bool english;

  @override
  State<_ApplySheet> createState() => _ApplySheetState();
}

class _ApplySheetState extends State<_ApplySheet> {
  final TextEditingController _note = TextEditingController();

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('${widget.name}-এ আবেদন', 'Apply to ${widget.name}'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'আপনার এলাকা ও অভিজ্ঞতা লিখুন, যাতে কোম্পানি সিদ্ধান্ত নিতে পারে।',
                'Write your area and experience so the company can decide.',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _note,
              maxLines: 3,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: t('আপনার নোট (ঐচ্ছিক)', 'Your note (optional)'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t('বাতিল', 'Cancel')),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(
                    _Application(_note.text.trim()),
                  ),
                  child: Text(t('আবেদন পাঠান', 'Send application')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Usage {
  const _Usage(this.quantity, this.reason);
  final int quantity;
  final String reason;
}

class _UseSheet extends StatefulWidget {
  const _UseSheet({required this.lot, required this.english});

  final SemenStockLot lot;
  final bool english;

  @override
  State<_UseSheet> createState() => _UseSheetState();
}

class _UseSheetState extends State<_UseSheet> {
  final TextEditingController _quantity = TextEditingController(text: '1');
  final TextEditingController _reason = TextEditingController();
  String? problem;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  void submit() {
    final quantity = int.tryParse(_quantity.text.trim());
    final available = widget.lot.onHand;
    if (quantity == null || quantity < 1 || quantity > available) {
      setState(
        () => problem = t(
          'সংখ্যাটি ১ থেকে $available এর মধ্যে হতে হবে।',
          'The count must be between 1 and $available.',
        ),
      );
      return;
    }
    final reason = _reason.text.trim();
    if (reason.length < 3) {
      setState(
        () => problem = t(
          'কোন সেবায় ব্যবহার হয়েছে লিখুন।',
          'Write what the straws were used for.',
        ),
      );
      return;
    }
    Navigator.of(context).pop(_Usage(quantity, reason));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('স্ট্র ব্যবহার', 'Use straws'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              t(
                '${widget.lot.batchNo ?? '—'} · হাতে ${widget.lot.onHand} স্ট্র',
                '${widget.lot.batchNo ?? '—'} · ${widget.lot.onHand} straws on hand',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _quantity,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('কত স্ট্র', 'How many straws'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLines: 2,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: t('কোন সেবায়', 'Used for'),
                border: const OutlineInputBorder(),
              ),
            ),
            if (problem != null) ...[
              const SizedBox(height: 4),
              Text(problem!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t('বাতিল', 'Cancel')),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: submit,
                  child: Text(t('ব্যবহার করুন', 'Use')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A confirmation of the count that arrived — the whole reason the technician has this screen.
class _Confirmation {
  const _Confirmation(this.quantity, this.reason);
  final int quantity;
  final String? reason;
}

class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({required this.issue, required this.english});

  final SemenCompanyIssue issue;
  final bool english;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  late final TextEditingController _quantity = TextEditingController(
    text: '${widget.issue.quantityIssued}',
  );
  final TextEditingController _reason = TextEditingController();
  String? problem;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  void submit() {
    final quantity = int.tryParse(_quantity.text.trim());
    final issued = widget.issue.quantityIssued;
    if (quantity == null || quantity < 0 || quantity > issued) {
      setState(
        () => problem = t(
          'সংখ্যাটি ০ থেকে $issued এর মধ্যে হতে হবে।',
          'The count must be between 0 and $issued.',
        ),
      );
      return;
    }
    final reason = _reason.text.trim();
    if (quantity != issued && reason.isEmpty) {
      setState(
        () => problem = t(
          'কম সংখ্যা হলে কারণ লিখুন।',
          'Write why the count is short.',
        ),
      );
      return;
    }
    Navigator.of(context).pop(
      _Confirmation(quantity, reason.isEmpty ? null : reason),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final issued = widget.issue.quantityIssued;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('ডেলিভারি বুঝে নিন', 'Confirm the delivery'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              t(
                'পাঠানো হয়েছে $issued স্ট্র · ব্যাচ ${widget.issue.batchNo}',
                '$issued straws issued · batch ${widget.issue.batchNo}',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _quantity,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: t('বাস্তবে পাওয়া স্ট্র', 'Straws actually received'),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              maxLines: 3,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: t('কারণ (সংখ্যা কম হলে)', 'Reason (if short)'),
                border: const OutlineInputBorder(),
              ),
            ),
            if (problem != null) ...[
              const SizedBox(height: 4),
              Text(problem!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(t('বাতিল', 'Cancel')),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: submit,
                  child: Text(t('নিশ্চিত করুন', 'Confirm')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.hint,
    required this.english,
  });

  final String title;
  final String hint;
  final bool english;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final TextEditingController _reason = TextEditingController();
  String? problem;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void submit() {
    final text = _reason.text.trim();
    // The server refuses anything shorter than ten characters; say so here rather than after a round trip.
    if (text.length < 10) {
      setState(() => problem = widget.english ? 'At least 10 characters.' : 'কমপক্ষে ১০ অক্ষর লিখুন।');
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _reason,
            autofocus: true,
            maxLines: 3,
            maxLength: 300,
            decoration: InputDecoration(hintText: widget.hint),
          ),
          if (problem != null)
            Text(problem!, style: TextStyle(color: theme.colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.english ? 'Cancel' : 'বাতিল'),
        ),
        FilledButton(
          onPressed: submit,
          child: Text(widget.english ? 'End link' : 'লিংক বন্ধ করুন'),
        ),
      ],
    );
  }
}
