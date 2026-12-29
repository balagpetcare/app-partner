/// E06 — the inbox, grouped by day.
///
/// Each row deep-links to the thing it is about, using the ids the server puts in the notification's metadata: a job,
/// a service record or a stock lot. A row whose notification has no id it can resolve opens nothing, because a tap
/// that lands nowhere is worse than a row that does not pretend to be a button.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../jobs/job_detail_page.dart';
import '../jobs/service_record_page.dart';
import '../stock/lot_page.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianNotificationsPage extends StatefulWidget {
  const TechnicianNotificationsPage({
    super.key,
    required this.api,
    required this.format,
    required this.english,
    this.errors,
  });

  final TechnicianApi api;
  final TechnicianFormat format;
  final bool english;
  final TechnicianErrors? errors;

  @override
  State<TechnicianNotificationsPage> createState() => _TechnicianNotificationsPageState();
}

class _TechnicianNotificationsPageState extends State<TechnicianNotificationsPage> {
  List<Json> _items = const [];
  String? _error;
  bool _loading = true;
  bool _busy = false;

  String t(String bn, String en) => widget.english ? en : bn;

  late final TechnicianErrors _errors =
      widget.errors ?? TechnicianErrors(english: widget.english);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final rows = await widget.api.notifications();
      if (!mounted) return;
      setState(() {
        _items = rows;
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

  Future<void> _markAll() async {
    setState(() => _busy = true);
    try {
      await widget.api.markAllNotificationsRead();
      if (!mounted) return;
      setState(() {
        _items = [
          for (final row in _items) {...row, 'readAt': '${row['readAt'] ?? DateTime.now().toIso8601String()}'},
        ];
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_errors.of(error).text(widget.english))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Json _meta(Json row) => row['metadata'] is Map ? Json.from(row['metadata'] as Map) : const {};

  bool _unread(Json row) => (row['readAt'] ?? '').toString().isEmpty || row['readAt'] == null;

  /// Today, yesterday, then the date itself — the same grouping the rest of the workspace uses for time.
  String _groupLabel(DateTime? at) {
    if (at == null) return t('আগে', 'Earlier');
    final today = TechnicianFormat.todayDhaka();
    final day = at.year * 10000 + at.month * 100 + at.day;
    final todayKey = today.year * 10000 + today.month * 100 + today.day;
    if (day == todayKey) return t('আজ', 'Today');
    if (day == todayKey - 1) return t('গতকাল', 'Yesterday');
    return widget.format.date(at);
  }

  Future<void> _open(Json row) async {
    final meta = _meta(row);
    final requestId = meta['serviceRequestId']?.toString();
    final recordId = meta['recordId']?.toString();
    final lotId = meta['lotId']?.toString();
    if (recordId != null && recordId.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianRecordPage(
            api: widget.api,
            format: widget.format,
            errors: _errors,
            english: widget.english,
            recordId: recordId,
          ),
        ),
      );
      return;
    }
    if (requestId != null && requestId.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianJobDetailPage(
            api: widget.api,
            format: widget.format,
            errors: _errors,
            english: widget.english,
            requestId: requestId,
          ),
        ),
      );
      return;
    }
    if (lotId != null && lotId.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianLotPage(
            api: widget.api,
            format: widget.format,
            errors: _errors,
            english: widget.english,
            lotId: lotId,
            title: t('লট', 'Lot'),
          ),
        ),
      );
    }
  }

  bool _opens(Json row) {
    final meta = _meta(row);
    return [meta['recordId'], meta['serviceRequestId'], meta['lotId']]
        .any((id) => id != null && id.toString().isNotEmpty);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final groups = <String, List<Json>>{};
    for (final row in _items) {
      final label = _groupLabel(TechnicianFormat.parse(row['createdAt']));
      groups.putIfAbsent(label, () => []).add(row);
    }
    final unread = _items.where(_unread).length;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('নোটিফিকেশন', 'Notifications'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: _busy ? null : _markAll,
              child: Text(t('সব পড়া হয়েছে', 'Mark all read')),
            ),
        ],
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
              const TechnicianLoadingList(rows: 4)
            else if (_error != null)
              TechnicianErrorState(
                message: _error!,
                onRetry: _load,
                retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
              )
            else if (_items.isEmpty)
              TechnicianEmpty(
                title: t('কোনো নোটিফিকেশন নেই', 'No notifications'),
                body: t(
                  'নতুন অনুরোধ, ডেলিভারি আর ফলোআপের খবর এখানে আসবে।',
                  'New requests, deliveries and follow-ups appear here.',
                ),
                icon: Icons.notifications_none_rounded,
              )
            else
              for (final group in groups.entries) ...[
                TechnicianSectionTitle(group.key),
                TechnicianCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TelemedTokens.spaceMD,
                    vertical: TelemedTokens.spaceXS,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < group.value.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: theme.dividerColor),
                        _row(theme, group.value[i]),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
              ],
          ],
        ),
      ),
    );
  }

  Widget _row(ThemeData theme, Json row) {
    final unread = _unread(row);
    final opens = _opens(row);
    final at = TechnicianFormat.parse(row['createdAt']);
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 6, right: TelemedTokens.spaceSM),
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: unread ? theme.colorScheme.primary : Colors.transparent,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${row['title'] ?? ''}'.trim(),
                  style: TechnicianText.form.copyWith(
                    fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if ('${row['body'] ?? ''}'.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    '${row['body']}'.trim(),
                    style: TechnicianText.helper.copyWith(color: theme.hintColor),
                  ),
                ],
                if (at != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    widget.format.time(at),
                    style: TechnicianText.helper.copyWith(color: theme.hintColor),
                  ),
                ],
              ],
            ),
          ),
          if (opens) Icon(Icons.chevron_right, color: theme.hintColor),
        ],
      ),
    );
    if (!opens) return content;
    return InkWell(
      onTap: () => _open(row),
      borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
      child: content,
    );
  }
}
