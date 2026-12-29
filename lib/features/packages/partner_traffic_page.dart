/// The partner's month in numbers: who saw them in the user app, who opened the profile, who asked for a service, and
/// from which area. Counts only. No customer is ever named here.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../technician/data/technician_errors.dart';
import '../technician/data/technician_format.dart';
import '../technician/theme/technician_theme.dart';
import '../technician/widgets/technician_forms.dart';
import '../technician/widgets/technician_indicators.dart';
import 'package_data.dart';

class PartnerTrafficPage extends StatefulWidget {
  const PartnerTrafficPage({super.key, required this.api, required this.english});

  final PartnerApi api;
  final bool english;

  static Future<void> open(BuildContext context, {required PartnerApi api, required bool english}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TechnicianTheme(
            english: english,
            child: PartnerTrafficPage(api: api, english: english),
          ),
        ),
      );

  @override
  State<PartnerTrafficPage> createState() => _PartnerTrafficPageState();
}

class _PartnerTrafficPageState extends State<PartnerTrafficPage> {
  late final _packages = PackageApi(widget.api);
  late final _format = TechnicianFormat(english: widget.english);
  late final _errors = TechnicianErrors(english: widget.english);
  Json? _data;
  String? _error;
  String? _month;
  String? _kind;
  bool _loading = true;

  /// Counts the loads, so a slow answer for a month the partner has left does not replace the one on screen.
  int _turn = 0;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final turn = ++_turn;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _packages.traffic(month: _month, kind: _kind);
      if (mounted && turn == _turn) setState(() => _data = data);
    } catch (error) {
      if (mounted && turn == _turn) setState(() => _error = _errors.of(error).text(widget.english));
    } finally {
      if (mounted && turn == _turn) setState(() => _loading = false);
    }
  }

  void _show({String? month, String? kind}) {
    _month = month ?? _month;
    _kind = kind ?? _kind;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('ভিজিটর ও অনুরোধ', 'Visitors and requests'), style: TechnicianText.section),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(3),
          child: _loading && data != null ? const LinearProgressIndicator(minHeight: 3) : const SizedBox(height: 3),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(TelemedTokens.spaceLG),
                children: [
                  if (_error != null)
                    TechnicianErrorState(
                      message: _error!,
                      onRetry: _load,
                      retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                    )
                  else if (data == null)
                    const TechnicianLoadingList()
                  else
                    ..._content(data),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _content(Json data) {
    final theme = Theme.of(context);
    final month = '${data['month']}';
    final kinds = (data['kinds'] as List? ?? []).whereType<String>().toList();
    final months = (data['months'] as List? ?? []).whereType<String>().toList();
    final totals = jsonMap(data['totals']), previous = jsonMap(data['previous']);
    final daily = jsonList(data['daily']);
    final areas = jsonList(data['areas']);
    final expected = data['expectedPerWeek'] is Map ? jsonMap(data['expectedPerWeek']) : null;
    final empty = ['visitors', 'requests'].every((key) => jsonInt(totals[key]) == 0);
    const gap = SizedBox(height: TelemedTokens.spaceXL);
    return [
      if (kinds.length > 1) ...[
        SegmentedButton<String>(
          segments: [
            for (final kind in kinds)
              ButtonSegment(
                value: kind,
                label: Text(kind == 'DOCTOR' ? t('ডাক্তার', 'Doctor') : t('প্রজনন সেবা', 'Breeding service')),
              ),
          ],
          selected: {'${data['kind']}'},
          onSelectionChanged: (value) => _show(kind: value.first),
        ),
        const SizedBox(height: TelemedTokens.spaceMD),
      ],
      DropdownButtonFormField<String>(
        key: ValueKey(month),
        initialValue: month,
        isExpanded: true,
        decoration: InputDecoration(labelText: t('মাস', 'Month')),
        items: [for (final m in months) DropdownMenuItem(value: m, child: Text(monthLabel(m, _format)))],
        onChanged: (value) {
          if (value != null && value != month) _show(month: value);
        },
      ),
      const SizedBox(height: TelemedTokens.spaceLG),
      _totals(totals, previous),
      const SizedBox(height: TelemedTokens.spaceMD),
      TechnicianNotice(
        tone: NoticeTone.info,
        text: [
          t(
            'গত ৭ দিনে অনুরোধ ${_format.number(jsonInt(data['requestsLast7Days']))}টি।',
            '${jsonInt(data['requestsLast7Days'])} requests in the last 7 days.',
          ),
          if (expected != null)
            t(
              'আপনার প্যাকেজে সপ্তাহে সম্ভাব্য ${_range(expected)}টি যোগাযোগ।',
              'Your package expects about ${_range(expected)} contacts a week.',
            ),
        ].join(' '),
      ),
      gap,
      if (empty)
        TechnicianEmpty(
          title: t('এই মাসে এখনো কেউ দেখেননি', 'No visitors this month yet'),
          body: t(
            'ইউজার অ্যাপের তালিকায় কেউ আপনাকে দেখলে এখানে হিসাব আসবে।',
            'Numbers appear once someone sees you in the user app.',
          ),
          icon: Icons.insights_outlined,
        )
      else ...[
        TechnicianSectionTitle(t('প্রতিদিনের ভিজিটর', 'Visitors by day')),
        TechnicianCard(child: DailyVisitorsChart(key: ValueKey('$month${data['kind']}'), days: daily, format: _format)),
        gap,
        TechnicianSectionTitle(t('কোন এলাকা থেকে', 'Where they are')),
        TechnicianCard(child: _areas(areas)),
      ],
      const SizedBox(height: TelemedTokens.spaceMD),
      Text(
        t(
          'একজন মানুষ মাসে কয়েকবার দেখলেও মাসের ভিজিটরে একবার ধরা হয়। ভিজিটরের পরিচয় দেখানো হয় না।',
          'A person who looks several times counts once for the month. Visitors are never named.',
        ),
        style: TechnicianText.helper.copyWith(color: theme.hintColor),
      ),
    ];
  }

  String _range(Json expected) {
    final from = _format.number(jsonInt(expected['min']));
    return expected['max'] == null ? from : '$from–${_format.number(jsonInt(expected['max']))}';
  }

  Widget _totals(Json totals, Json previous) {
    final tiles = [
      ('visitors', Icons.visibility_outlined, t('ভিজিটর', 'Visitors')),
      ('opened', Icons.touch_app_outlined, t('প্রোফাইলে ক্লিক', 'Profile clicks')),
      ('contacted', Icons.forum_outlined, t('যোগাযোগে ক্লিক', 'Contact clicks')),
      ('requests', Icons.assignment_turned_in_outlined, t('সেবার অনুরোধ', 'Service requests')),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final columns = box.maxWidth >= 560 ? 4 : 2;
        const gap = TelemedTokens.spaceMD;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (key, icon, label) in tiles)
              SizedBox(width: width, child: _tile(icon, label, jsonInt(totals[key]), jsonInt(previous[key]))),
          ],
        );
      },
    );
  }

  Widget _tile(IconData icon, String label, int value, int before) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: TechnicianCard(
        padding: const EdgeInsets.all(TelemedTokens.spaceMD),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: theme.colorScheme.primary),
            const SizedBox(height: TelemedTokens.spaceXS),
            Text(_format.number(value), style: theme.textTheme.headlineSmall),
            Text(label, style: TechnicianText.body),
            Text(
              t('আগের মাসে ${_format.number(before)}', '$before the month before'),
              style: TechnicianText.helper.copyWith(color: theme.hintColor),
            ),
          ],
        ),
      ),
    );
  }

  Widget _areas(List<Json> areas) {
    final theme = Theme.of(context);
    final most = areas.fold(1, (m, a) => math.max(m, jsonInt(a['visitors'])));
    return Column(
      children: [
        for (final (index, area) in areas.indexed) ...[
          if (index > 0) const SizedBox(height: TelemedTokens.spaceLG),
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text(_areaName(area), style: TechnicianText.form)),
                    const SizedBox(width: TelemedTokens.spaceSM),
                    Text(
                      t('${_format.number(jsonInt(area['visitors']))} জন', _format.number(jsonInt(area['visitors']))),
                      style: TechnicianText.form.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                const SizedBox(height: TelemedTokens.spaceXS),
                ExcludeSemantics(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FractionallySizedBox(
                      widthFactor: jsonInt(area['visitors']) / most,
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceXS),
                Text(
                  t(
                    'প্রোফাইলে ক্লিক ${_format.number(jsonInt(area['opened']))}, অনুরোধ ${_format.number(jsonInt(area['requests']))}',
                    '${jsonInt(area['opened'])} profile clicks, ${jsonInt(area['requests'])} requests',
                  ),
                  style: TechnicianText.helper.copyWith(color: theme.hintColor),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  String _areaName(Json area) {
    final names = [area['upazila'], area['district']].whereType<String>().where((n) => n.isNotEmpty);
    return names.isEmpty ? t('এলাকা জানা যায়নি', 'Area not known') : names.join(', ');
  }
}

/// One bar a day. Touching or dragging across the chart names the day and its numbers above the bars.
class DailyVisitorsChart extends StatefulWidget {
  const DailyVisitorsChart({super.key, required this.days, required this.format});

  final List<Json> days;
  final TechnicianFormat format;

  @override
  State<DailyVisitorsChart> createState() => _DailyVisitorsChartState();
}

class _DailyVisitorsChartState extends State<DailyVisitorsChart> {
  static const _height = 140.0;

  /// Room for a whole month, so ten days into it the bars do not stretch across the card.
  static const _slots = 31;

  int? _selected;

  String t(String bn, String en) => widget.format.english ? en : bn;

  int _visitors(Json day) => jsonInt(day['visitors']);

  void _pick(double x, double width) {
    final index = (x / width * _slots).floor();
    if (index >= 0 && index < widget.days.length && index != _selected) setState(() => _selected = index);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final f = widget.format;
    final days = widget.days;
    if (days.isEmpty) return const SizedBox.shrink();
    final most = days.map(_visitors).fold(0, math.max);
    // Until a day is touched, the busiest one is named.
    final busiest = days.indexWhere((d) => _visitors(d) == most);
    final shown = days[_selected ?? busiest];
    final date = f.shortDate(TechnicianFormat.parse('${shown['date']}T00:00:00+06:00'));
    final helper = TechnicianText.helper.copyWith(color: theme.hintColor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: _selected != null,
          child: Text(
            _selected == null
                ? t('সবচেয়ে বেশি $date: ${f.number(most)} জন', 'Busiest day $date: ${f.number(most)}')
                : t('$date: ${f.number(_visitors(shown))} জন', '$date: ${f.number(_visitors(shown))}'),
            style: TechnicianText.form.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          t(
            'প্রোফাইলে ক্লিক ${f.number(jsonInt(shown['opened']))}, অনুরোধ ${f.number(jsonInt(shown['requests']))}',
            '${jsonInt(shown['opened'])} profile clicks, ${jsonInt(shown['requests'])} requests',
          ),
          style: helper,
        ),
        const SizedBox(height: TelemedTokens.spaceMD),
        LayoutBuilder(
          builder: (context, box) => Semantics(
            label: t('প্রতিদিনের ভিজিটরের চিত্র। আঙুল টেনে দিন বদলান।', 'Chart of visitors by day. Drag to change the day.'),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => _pick(d.localPosition.dx, box.maxWidth),
              onHorizontalDragUpdate: (d) => _pick(d.localPosition.dx, box.maxWidth),
              child: Container(
                height: _height,
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: theme.dividerColor))),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (var i = 0; i < _slots; i++)
                      Expanded(
                        child: i >= days.length || most == 0
                            ? const SizedBox.shrink()
                            : Container(
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                height: (_height - 1) * _visitors(days[i]) / most,
                                decoration: BoxDecoration(
                                  color: _selected == null || _selected == i
                                      ? theme.colorScheme.primary
                                      : theme.colorScheme.primary.withValues(alpha: .4),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: TelemedTokens.spaceXS),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final day in const [1, 8, 15, 22, 29])
                Expanded(flex: day == 29 ? 3 : 7, child: Text(f.number(day), style: helper, softWrap: false)),
            ],
          ),
        ),
      ],
    );
  }
}
