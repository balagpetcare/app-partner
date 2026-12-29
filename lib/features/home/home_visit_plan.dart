import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

/// One planned home-visit window: a date, a time range and the area served.
class HomePlanEntry {
  HomePlanEntry(this.date, this.start, this.end, this.area, [this.free]);
  factory HomePlanEntry.fromJson(Map json) => HomePlanEntry(
    json['date'] as String,
    json['startMinute'] as int,
    json['endMinute'] as int,
    Json.from(json['area'] as Map),
    json['freeSlots'] as int?,
  );
  final String date;
  final int start, end;
  final Json area;

  /// Times still open for booking, as counted by the server. Null until saved.
  final int? free;

  Json toBody() => {
    'date': date,
    'startMinute': start,
    'endMinute': end,
    'areaId': area['id'],
  };
}

/// The doctor plans up to a month of home visits: which area on which day.
class HomeVisitPlanPage extends StatefulWidget {
  const HomeVisitPlanPage({
    super.key,
    required this.api,
    required this.english,
  });
  final PartnerApi api;
  final bool english;
  @override
  State<HomeVisitPlanPage> createState() => _HomeVisitPlanPageState();
}

class _HomeVisitPlanPageState extends State<HomeVisitPlanPage> {
  static const path = '/api/mobile/partner/home-plan';
  static const maxPerDay = 4, minMinutes = 20;
  static const bnDays = ['সোম', 'মঙ্গল', 'বুধ', 'বৃহঃ', 'শুক্র', 'শনি', 'রবি'];
  static const enDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const bnMonths = [
    'জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', //
    'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর',
  ];
  static const enMonths = [
    'January', 'February', 'March', 'April', 'May', 'June', //
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  List<HomePlanEntry> entries = [];
  List<Json> approvedAreas = [];
  List<String> days = [];
  final selected = <String>{};
  bool loading = true, saving = false, dirty = false;
  String? error, notice;

  String t(String bn, String en) => widget.english ? en : bn;
  String digits(Object value) => widget.english
      ? '$value'
      : '$value'.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
        );
  String areaName(Map area) {
    final name =
        (widget.english ? area['name'] : area['nameBn'] ?? area['name'])
            .toString();
    final parent = area['parentNameBn'];
    return widget.english || parent == null || area['type'] == 'DISTRICT'
        ? name
        : '$name, $parent';
  }

  DateTime dateOf(String key) => DateTime.parse('${key}T00:00:00Z');
  String dayName(DateTime d) => (widget.english ? enDays : bnDays)[d.weekday - 1];
  String dateLabel(String key) {
    final d = dateOf(key);
    return '${dayName(d)}, ${digits(d.day)} ${(widget.english ? enMonths : bnMonths)[d.month - 1]}';
  }

  String time(int minute) {
    final h = minute ~/ 60 % 24;
    final m = (minute % 60).toString().padLeft(2, '0');
    final h12 = h % 12 == 0 ? 12 : h % 12;
    if (widget.english) return '$h12:$m ${h < 12 ? 'AM' : 'PM'}';
    final part = h < 4
        ? 'রাত'
        : h < 12
        ? 'সকাল'
        : h < 16
        ? 'দুপুর'
        : h < 18
        ? 'বিকেল'
        : h < 20
        ? 'সন্ধ্যা'
        : 'রাত';
    return '$part ${digits('$h12:$m')}';
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  void apply(Json data) {
    entries = (data['entries'] as List? ?? [])
        .whereType<Map>()
        .map(HomePlanEntry.fromJson)
        .toList();
    approvedAreas = (data['approvedAreas'] as List? ?? [])
        .whereType<Map>()
        .map(Json.from)
        .toList();
    final from = dateOf(data['from'] as String);
    days = [
      for (var i = 0; i < (data['days'] as int); i++)
        from.add(Duration(days: i)).toIso8601String().substring(0, 10),
    ];
    selected.clear();
    dirty = false;
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await widget.api.request('GET', path);
      if (mounted) setState(() => apply(data));
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('শিডিউল আনা যায়নি।', 'Could not load the schedule.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = notice = null;
    });
    try {
      final data = await widget.api.request(
        'PUT',
        path,
        body: {'entries': entries.map((e) => e.toBody()).toList()},
      );
      if (!mounted) return;
      setState(() {
        apply(data);
        notice = t(
          'শিডিউল সংরক্ষিত হয়েছে। গ্রাহক আপনার প্রোফাইলে এটি দেখবেন।',
          'Schedule saved. Customers see it on your profile.',
        );
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('শিডিউল সংরক্ষণ করা যায়নি।', 'Could not save the schedule.'),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> assign() async {
    final result = await Navigator.of(context).push<_Window>(
      MaterialPageRoute(
        builder: (_) => _WindowForm(
          api: widget.api,
          english: widget.english,
          areas: approvedAreas,
          areaName: areaName,
          time: time,
          minMinutes: minMinutes,
          dayCount: digits(selected.length),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final clash = selected.where((day) {
      final same = entries.where((e) => e.date == day);
      return same.length >= maxPerDay ||
          same.any((e) => result.start < e.end && e.start < result.end);
    }).toList()..sort();
    setState(() {
      notice = null;
      error = clash.isEmpty
          ? null
          : t(
              '${clash.map(dateLabel).join('; ')}: এই সময়ে আগে থেকেই শিডিউল আছে, তাই যোগ হয়নি।',
              '${clash.map(dateLabel).join('; ')}: already scheduled at this time, so not added.',
            );
      final added = selected.where((d) => !clash.contains(d));
      if (added.isNotEmpty) dirty = true;
      entries = [
        ...entries,
        for (final day in added)
          HomePlanEntry(day, result.start, result.end, result.area),
      ]..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate != 0 ? byDate : a.start - b.start;
      });
      selected.clear();
    });
  }

  Future<bool> confirmLeave() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t('সংরক্ষণ না করে ফিরবেন?', 'Leave without saving?')),
          content: Text(
            t(
              'শিডিউলের পরিবর্তন মুছে যাবে।',
              'Your schedule changes will be lost.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('থাকুন', 'Stay')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('ফিরে যান', 'Leave')),
            ),
          ],
        ),
      ) ??
      false;

  Widget calendar(ThemeData theme) {
    final lead = dateOf(days.first).weekday - 1;
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (final day in days) dayCell(theme, day),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }
    return Column(
      children: [
        Row(
          children: [
            for (final name in widget.english ? enDays : bnDays)
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(name, style: theme.textTheme.labelMedium),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < cells.length; i += 7)
          Row(
            children: [
              for (final cell in cells.sublist(i, i + 7)) Expanded(child: cell),
            ],
          ),
      ],
    );
  }

  Widget dayCell(ThemeData theme, String day) {
    final scheme = theme.colorScheme;
    final count = entries.where((e) => e.date == day).length;
    final chosen = selected.contains(day);
    final foreground = chosen
        ? scheme.onPrimary
        : count > 0
        ? scheme.onPrimaryContainer
        : scheme.onSurface;
    return Semantics(
      button: true,
      selected: chosen,
      excludeSemantics: true,
      label:
          '${dateLabel(day)}${count > 0 ? t(', ${digits(count)}টি সময় দেওয়া আছে', ', $count planned') : ''}',
      onTap: saving ? null : () => toggle(day),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: chosen
              ? scheme.primary
              : count > 0
              ? scheme.primaryContainer
              : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: saving ? null : () => toggle(day),
            child: SizedBox(
              height: 52,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    child: Text(
                      digits(dateOf(day).day),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: foreground,
                      ),
                    ),
                  ),
                  if (count > 0)
                    Icon(Icons.home_outlined, size: 14, color: foreground),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void toggle(String day) => setState(() {
    if (!selected.remove(day)) selected.add(day);
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final planned = entries.map((e) => e.date).toSet().toList()..sort();
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await confirmLeave() && mounted) {
          setState(() => dirty = false);
          WidgetsBinding.instance.addPostFrameCallback((_) => navigator.pop());
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(t('হোম ভিজিটের শিডিউল', 'Home visit schedule')),
        ),
        bottomNavigationBar: !dirty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton.icon(
                    onPressed: saving ? null : save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(
                      saving
                          ? t('সংরক্ষণ হচ্ছে…', 'Saving…')
                          : t('শিডিউল সংরক্ষণ করুন', 'Save schedule'),
                    ),
                  ),
                ),
              ),
        body: SafeArea(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : days.isEmpty
              ? Center(
                  child: TextButton.icon(
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                    label: Text(error ?? t('আবার চেষ্টা করুন', 'Retry')),
                  ),
                )
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (approvedAreas.isEmpty)
                          Text(
                            t(
                              'আগে সেবার এলাকা অনুমোদন করিয়ে নিন। তারপর কোন দিন কোথায় যাবেন তা ঠিক করতে পারবেন।',
                              'Get a service area approved first. Then you can plan where you visit each day.',
                            ),
                          )
                        else ...[
                          Text(
                            t('কোন কোন দিন যাবেন?', 'Which days will you visit?'),
                            style: theme.textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            t(
                              'এক বা একাধিক দিন বেছে এলাকা ও সময় দিন। একই দিনে আলাদা সময়ে আলাদা এলাকাও দেওয়া যায়।',
                              'Pick one or more days, then set the area and time. One day can cover different areas at different times.',
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final (count, label) in [
                                (7, t('১ সপ্তাহ', '1 week')),
                                (15, t('১৫ দিন', '15 days')),
                                (20, t('২০ দিন', '20 days')),
                                (days.length, t('১ মাস', '1 month')),
                              ])
                                ActionChip(
                                  label: Text(label),
                                  onPressed: saving
                                      ? null
                                      : () => setState(
                                          () => selected
                                            ..clear()
                                            ..addAll(days.take(count)),
                                        ),
                                ),
                              if (selected.isNotEmpty)
                                ActionChip(
                                  avatar: const Icon(Icons.close, size: 18),
                                  label: Text(t('বাছাই মুছুন', 'Clear')),
                                  onPressed: () => setState(selected.clear),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '${dateLabel(days.first)} – ${dateLabel(days.last)}',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 8),
                          calendar(theme),
                          const SizedBox(height: 12),
                          FilledButton.tonalIcon(
                            onPressed: saving || selected.isEmpty
                                ? null
                                : assign,
                            icon: const Icon(Icons.add_location_alt_outlined),
                            label: Text(
                              selected.isEmpty
                                  ? t('আগে দিন বাছুন', 'Pick days first')
                                  : t(
                                      '${digits(selected.length)} দিনে এলাকা ও সময় দিন',
                                      'Set area and time for ${selected.length} days',
                                    ),
                            ),
                          ),
                        ],
                        if (error != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            error!,
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                        ],
                        if (notice != null) ...[
                          const SizedBox(height: 12),
                          Text(notice!),
                        ],
                        const SizedBox(height: 24),
                        Text(
                          t('আপনার শিডিউল', 'Your schedule'),
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 4),
                        if (planned.isEmpty)
                          Text(
                            t(
                              'এখনও শিডিউল দেননি। শিডিউল না দেওয়া পর্যন্ত আপনার সাপ্তাহিক সময় অনুযায়ী হোম ভিজিট বুক হবে।',
                              'No plan yet. Until you add one, home visits follow your weekly hours.',
                            ),
                          )
                        else
                          Text(
                            t(
                              'গ্রাহক শুধু এই দিন, সময় ও এলাকায় হোম ভিজিট বুক করতে পারবেন। আগে নেওয়া বুকিং বদলাবে না।',
                              'Customers can only book home visits on these days, times and areas. Existing bookings stay unchanged.',
                            ),
                          ),
                        for (final day in planned) ...[
                          const SizedBox(height: 12),
                          Text(
                            dateLabel(day),
                            style: theme.textTheme.titleMedium,
                          ),
                          for (final e in entries.where((e) => e.date == day))
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.location_on_outlined),
                              title: Text(areaName(e.area)),
                              subtitle: Text(
                                [
                                  '${time(e.start)} – ${time(e.end)}',
                                  if (e.free != null)
                                    e.free == 0
                                        ? t('ফাঁকা নেই', 'Full')
                                        : t(
                                            '${digits(e.free!)}টি সময় ফাঁকা',
                                            '${e.free} free',
                                          ),
                                ].join(' · '),
                              ),
                              trailing: IconButton(
                                tooltip: t('সরান', 'Remove'),
                                icon: const Icon(Icons.delete_outline),
                                onPressed: saving
                                    ? null
                                    : () => setState(() {
                                        entries.remove(e);
                                        dirty = true;
                                        notice = null;
                                      }),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

typedef _Window = ({int start, int end, Json area});

class _WindowForm extends StatefulWidget {
  const _WindowForm({
    required this.api,
    required this.english,
    required this.areas,
    required this.areaName,
    required this.time,
    required this.minMinutes,
    required this.dayCount,
  });
  final PartnerApi api;
  final bool english;
  final List<Json> areas;
  final String Function(Map) areaName;
  final String Function(int) time;
  final int minMinutes;
  final String dayCount;
  @override
  State<_WindowForm> createState() => _WindowFormState();
}

class _WindowFormState extends State<_WindowForm> {
  late Json area = widget.areas.first;

  /// Null means the whole approved area.
  Json? part;
  List<Json> parts = [];
  bool loading = false, partsFailed = false;
  int start = 540, end = 1020;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    loadParts();
  }

  Future<void> loadParts() async {
    final id = area['id'];
    setState(() {
      part = null;
      parts = [];
      partsFailed = false;
      loading = area['type'] == 'DISTRICT';
    });
    if (!loading) return;
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/area/children?parentId=${Uri.encodeQueryComponent('$id')}',
      );
      if (!mounted || area['id'] != id) return;
      setState(
        () => parts = (data['items'] as List? ?? [])
            .whereType<Map>()
            .map(
              (a) => Json.from(a)
                ..['type'] ??= 'UPAZILA'
                ..['parentNameBn'] = area['nameBn'],
            )
            .where((a) => a['type'] == 'UPAZILA')
            .toList(),
      );
    } catch (_) {
      if (mounted && area['id'] == id) setState(() => partsFailed = true);
    } finally {
      if (mounted && area['id'] == id) setState(() => loading = false);
    }
  }

  Future<void> pick(bool first) async {
    final current = (first ? start : end) % 1440;
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (value == null || !mounted) return;
    final minutes = value.hour * 60 + value.minute;
    setState(() {
      if (first) {
        start = minutes;
      } else {
        end = minutes == 0 ? 1440 : minutes;
      }
      error = null;
    });
  }

  void submit() {
    if (end - start < widget.minMinutes) {
      setState(
        () => error = t(
          'শেষের সময় শুরুর অন্তত ২০ মিনিট পরে দিন।',
          'End at least 20 minutes after the start.',
        ),
      );
      return;
    }
    Navigator.pop(context, (start: start, end: end, area: part ?? area));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('এলাকা ও সময়', 'Area and time'))),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                t(
                  'বাছাই করা ${widget.dayCount} দিনে এই এলাকা ও সময় যোগ হবে।',
                  'This is added to the ${widget.dayCount} days you picked.',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: area['id'] as String,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: t('অনুমোদিত এলাকা', 'Approved area'),
                ),
                items: [
                  for (final a in widget.areas)
                    DropdownMenuItem(
                      value: a['id'] as String,
                      child: Text(
                        widget.areaName(a),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (id) {
                  area = widget.areas.firstWhere((a) => a['id'] == id);
                  loadParts();
                },
              ),
              const SizedBox(height: 12),
              if (loading) const LinearProgressIndicator(),
              if (partsFailed)
                TextButton.icon(
                  onPressed: loadParts,
                  icon: const Icon(Icons.refresh),
                  label: Text(
                    t(
                      'উপজেলা আনা যায়নি, আবার চেষ্টা করুন',
                      'Could not load upazilas. Retry',
                    ),
                  ),
                ),
              if (parts.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey(area['id']),
                  initialValue: '',
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: t('উপজেলা', 'Upazila'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(t('পুরো জেলা', 'Whole district')),
                    ),
                    for (final a in parts)
                      DropdownMenuItem(
                        value: a['id'] as String,
                        child: Text(
                          (widget.english
                                  ? a['name']
                                  : a['nameBn'] ?? a['name'])
                              .toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(
                    () => part = parts.where((a) => a['id'] == id).firstOrNull,
                  ),
                ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(t('শুরু', 'Start')),
                trailing: Text(
                  widget.time(start),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                onTap: () => pick(true),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(t('শেষ', 'End')),
                trailing: Text(
                  widget.time(end),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                onTap: () => pick(false),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: submit,
                child: Text(t('শিডিউলে যোগ করুন', 'Add to schedule')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
