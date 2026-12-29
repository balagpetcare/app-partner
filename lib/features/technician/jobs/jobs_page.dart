/// B02 — the job list, one tab per stage, with the server's counts on the strip.
///
/// Each tab loads on first look and keeps what it loaded: a technician who flips to স্টক and back should not watch the
/// list reload. Pull down reloads the tab in front, and completing a job anywhere bumps the revision so the next look
/// is fresh.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_draft_store.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';
import 'job_card.dart';
import 'job_detail_page.dart';
import 'record_flow_page.dart';

class TechnicianJobsPage extends StatefulWidget {
  const TechnicianJobsPage({
    super.key,
    required this.api,
    required this.format,
    required this.errors,
    required this.english,
    this.revision = 0,
    this.onChanged,
    this.drafts,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final TechnicianErrors errors;
  final bool english;
  final int revision;
  final VoidCallback? onChanged;

  /// Where unsent records are read from. Tests pass a store; a handset uses the same secure storage the record flow
  /// writes to, so the two always agree about what is still waiting.
  final TechnicianDraftStore? drafts;

  @override
  State<TechnicianJobsPage> createState() => _TechnicianJobsPageState();
}

class _TechnicianJobsPageState extends State<TechnicianJobsPage>
    with SingleTickerProviderStateMixin {
  static const _tabs = <({String key, String bn, String en})>[
    (key: 'new', bn: 'নতুন', en: 'New'),
    (key: 'accepted', bn: 'গৃহীত', en: 'Accepted'),
    (key: 'ongoing', bn: 'চলছে', en: 'Ongoing'),
    (key: 'completed', bn: 'সম্পন্ন', en: 'Completed'),
    (key: 'cancelled', bn: 'বাতিল', en: 'Cancelled'),
  ];

  late final TabController _controller = TabController(
    length: _tabs.length,
    vsync: this,
  )..addListener(_onTabChanged);

  final Map<String, List<TechnicianRequest>> _items = {};
  final Map<String, String?> _errors = {};
  final Set<String> _loading = {};

  RequestTabCounts? _counts;

  late final TechnicianDraftStore _drafts = widget.drafts ?? TechnicianDraftStore();

  /// Records written on this handset that the server has not confirmed. Read once per look at the tab and again after
  /// a retry, so a record that lands disappears from here without a restart.
  List<Map<String, dynamic>> _unsent = const [];

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load(_tabs.first.key);
    _loadCounts();
    _loadUnsent();
  }

  @override
  void didUpdateWidget(TechnicianJobsPage old) {
    super.didUpdateWidget(old);
    if (old.revision != widget.revision) {
      _items.clear();
      _load(_tabs[_controller.index].key);
      _loadCounts();
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_controller.indexIsChanging) return;
    final tab = _tabs[_controller.index].key;
    if (!_items.containsKey(tab) && !_loading.contains(tab)) _load(tab);
  }

  Future<void> _loadCounts() async {
    try {
      final counts = await widget.api.requestCounts();
      if (mounted) setState(() => _counts = counts);
    } catch (_) {
      // The counts are decoration; the list itself is the screen, and it reports its own failure.
    }
  }

  Future<void> _loadUnsent() async {
    final owner = await widget.api.ownerId();
    if (owner == null || !mounted) return;
    final drafts = await _drafts.loadAll(owner);
    if (!mounted) return;
    setState(() {
      _unsent = drafts.where((d) => d['pendingSend'] == true).toList()
        ..sort(
          (a, b) => '${b['inseminationAt'] ?? ''}'.compareTo(
            '${a['inseminationAt'] ?? ''}',
          ),
        );
    });
  }

  /// Opens the record flow on the request the draft belongs to. The flow reads the same draft back and settles it
  /// against the server before offering the retry, so an already-delivered record is not sent twice.
  Future<void> _retryUnsent(Map<String, dynamic> draft) async {
    final requestId = '${draft['requestId'] ?? ''}';
    if (requestId.isEmpty) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TechnicianRecordFlowPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          requestId: requestId,
          animalType: '${draft['animalType'] ?? 'CATTLE'}',
          requestedBreed: draft['breed'] as String?,
          animalName: draft['animalName'] as String?,
          drafts: _drafts,
        ),
      ),
    );
    if (!mounted) return;
    await _loadUnsent();
    _items.clear();
    await _load(_tabs[_controller.index].key);
    await _loadCounts();
    widget.onChanged?.call();
  }

  Future<void> _load(String tab) async {
    setState(() {
      _loading.add(tab);
      _errors[tab] = null;
    });
    try {
      final page = await widget.api.requests(tab: tab, limit: 50);
      if (!mounted) return;
      setState(() {
        _items[tab] = page.items;
        _loading.remove(tab);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errors[tab] = widget.errors.of(error).text(widget.english);
        _loading.remove(tab);
        _items.remove(tab);
      });
    }
  }

  Future<void> _open(TechnicianRequest request) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TechnicianJobDetailPage(
          api: widget.api,
          format: widget.format,
          errors: widget.errors,
          english: widget.english,
          requestId: request.id,
        ),
      ),
    );
    if (!mounted) return;
    if (changed == true) {
      _items.clear();
      await _load(_tabs[_controller.index].key);
      await _loadCounts();
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                TelemedTokens.spaceLG,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceSM,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  t('কাজ', 'Jobs'),
                  style: TechnicianText.screenTitle.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
            ),
            if (_unsent.isNotEmpty) _unsentSection(theme),
            TabBar(
              controller: _controller,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: theme.colorScheme.primary,
              unselectedLabelColor: theme.hintColor,
              indicatorColor: theme.colorScheme.primary,
              dividerColor: theme.dividerColor,
              tabs: [
                for (final tab in _tabs)
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(t(tab.bn, tab.en)),
                        if ((_counts?.of(tab.key) ?? 0) > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(
                                TelemedTokens.radiusPill,
                              ),
                            ),
                            child: Text(
                              widget.format.digits('${_counts!.of(tab.key)}'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _controller,
                children: [
                  for (final tab in _tabs) _body(tab.key),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Records still on the handset, above the tabs so they are seen before any list: the whole point of keeping them is
  /// that they are not lost, and a technician who cannot see one will not resend it.
  Widget _unsentSection(ThemeData theme) {
    final warning = theme.colorScheme.error;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TelemedTokens.spaceLG,
        0,
        TelemedTokens.spaceLG,
        TelemedTokens.spaceMD,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(TelemedTokens.spaceMD),
            decoration: BoxDecoration(
              color: warning.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.wifi_off, size: 18, color: warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t(
                      'রেকর্ড ফোনে রাখা আছে। সংযোগ এলে আবার পাঠান।',
                      'The record is kept on this phone. Send it again once you have signal.',
                    ),
                    style: TechnicianText.helper.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          TechnicianSectionTitle(
            t(
              'পাঠানো বাকি ${widget.format.digits('${_unsent.length}')}টি',
              '${widget.format.digits('${_unsent.length}')} not sent',
            ),
          ),
          for (final draft in _unsent) ...[
            _unsentCard(theme, draft),
            const SizedBox(height: TelemedTokens.spaceSM),
          ],
        ],
      ),
    );
  }

  Widget _unsentCard(ThemeData theme, Map<String, dynamic> draft) {
    final name = '${draft['animalName'] ?? ''}'.trim();
    final breed = '${draft['breed'] ?? ''}'.trim();
    final total = TechnicianFormat.parseAmount(draft['total']);
    final straws = (draft['strawCount'] as num?)?.toInt() ?? 1;
    final facts = [
      if (breed.isNotEmpty) breed,
      t(
        '${widget.format.digits('$straws')}টি স্ট্র',
        '${widget.format.digits('$straws')} straws',
      ),
      if (total != null) widget.format.taka(total),
    ].join(', ');
    return TechnicianCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.assignment_outlined,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: TelemedTokens.spaceMD),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? t('রেকর্ড', 'Record') : name,
                      style: TechnicianText.form.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      facts,
                      style: TechnicianText.helper.copyWith(color: theme.hintColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: TelemedTokens.spaceSM),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: TelemedTokens.warningContainer,
                borderRadius: BorderRadius.circular(TelemedTokens.radiusPill),
              ),
              child: Text(
                t('পাঠানো বাকি', 'Not sent'),
                style: TechnicianText.helper.copyWith(
                  fontWeight: FontWeight.w700,
                  color: TelemedTokens.onWarningContainer,
                ),
              ),
            ),
          ),
          const SizedBox(height: TelemedTokens.spaceSM),
          Text(
            t(
              'সার্ভারে পৌঁছানো পর্যন্ত কাজটি "সম্পন্ন" গণনা হবে না।',
              'The job is not counted as done until this reaches the server.',
            ),
            style: TechnicianText.helper.copyWith(color: theme.hintColor),
          ),
          const SizedBox(height: TelemedTokens.spaceMD),
          FilledButton(
            onPressed: () => _retryUnsent(draft),
            child: Text(t('আবার পাঠান', 'Send again')),
          ),
        ],
      ),
    );
  }

  Widget _body(String tab) {
    final loading = _loading.contains(tab);
    final error = _errors[tab];
    final items = _items[tab];
    if (loading && items == null) {
      return ListView(
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        children: const [TechnicianLoadingList(rows: 4)],
      );
    }
    if (error != null) {
      return ListView(
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        children: [
          TechnicianErrorState(
            message: error,
            onRetry: () => _load(tab),
            retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
          ),
        ],
      );
    }
    final rows = items ?? const <TechnicianRequest>[];
    if (rows.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => _load(tab),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(TelemedTokens.spaceLG),
          children: [
            TechnicianEmpty(
              title: switch (tab) {
                'new' => t('নতুন কোনো অনুরোধ নেই', 'No new requests'),
                'accepted' => t('গৃহীত কোনো কাজ নেই', 'Nothing accepted yet'),
                'ongoing' => t('চলমান কোনো কাজ নেই', 'No job in progress'),
                'completed' => t('সম্পন্ন কোনো কাজ নেই', 'Nothing completed yet'),
                _ => t('বাতিল কোনো কাজ নেই', 'Nothing cancelled'),
              },
              body: tab == 'new'
                  ? t(
                      'অনলাইনে থাকলে নতুন অনুরোধ এখানে আসবে।',
                      'New requests arrive here while you are online.',
                    )
                  : null,
              icon: Icons.assignment_outlined,
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(tab),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(TelemedTokens.spaceLG),
        itemCount: rows.length,
        separatorBuilder: (_, _) =>
            const SizedBox(height: TelemedTokens.spaceMD),
        itemBuilder: (context, index) => TechnicianJobCard(
          request: rows[index],
          format: widget.format,
          english: widget.english,
          onTap: () => _open(rows[index]),
        ),
      ),
    );
  }
}
