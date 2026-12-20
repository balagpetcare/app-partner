import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';

class TelemedDoctorDashboard extends StatelessWidget {
  const TelemedDoctorDashboard({super.key, required this.english, required this.online,
    required this.requests, required this.activeCount, required this.onOnline,
    required this.onDetails, required this.onAccept, this.onTask, this.tasks = const [],
    this.todayCalls, this.busy = false, this.onInbox, this.onSection});
  final bool english, online, busy;
  final List<Map<String, dynamic>> requests, tasks;
  final int activeCount;
  final int? todayCalls;
  final ValueChanged<bool> onOnline;
  final ValueChanged<Map<String, dynamic>> onDetails, onAccept;
  final ValueChanged<Map<String, dynamic>>? onTask;
  final VoidCallback? onInbox;
  final ValueChanged<int>? onSection;
  String t(String bn, String en) => english ? en : bn;
  String n(Object? v) => english ? '${v ?? '—'}' : '${v ?? '—'}'.replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    final title = TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    Widget panel(Widget child) => Card(color: c.surface, margin: EdgeInsets.zero, elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
        side: BorderSide(color: c.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(TelemedTokens.spaceMD), child: child));
    return Material(color: c.surfaceContainerLow, child: ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
      Row(children: [
        Expanded(child: Text(t('টেলিমেডিসিন', 'Telemedicine'), style: TelemedTheme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700))),
        if (onInbox != null) IconButton(tooltip: t('বার্তা', 'Messages'), onPressed: onInbox, icon: const Icon(Icons.notifications_outlined)),
        if (onSection != null) PopupMenuButton<int>(onSelected: onSection, itemBuilder: (_) => [
          PopupMenuItem(value: 1, child: Text(t('অনুরোধ', 'Requests'))),
          PopupMenuItem(value: 2, child: Text(t('সেশন', 'Sessions'))),
          PopupMenuItem(value: 3, child: Text(t('সময়সূচি', 'Schedule'))),
        ]),
      ]),
      const SizedBox(height: 12),
      panel(Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(online ? t('আমি অনলাইন আছি', 'I am online') : t('আমি অফলাইন আছি', 'I am offline'), style: title),
          const SizedBox(height: 4),
          Text(t('রোগীরা আপনাকে দেখতে ও অনুরোধ পাঠাতে পারবে', 'Patients can see you and send requests')),
        ])),
        Switch(value: online, onChanged: busy ? null : onOnline),
      ])),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (i, metric) in [(requests.length, t('নতুন অনুরোধ', 'New requests')),
          (activeCount, t('চলমান চ্যাট', 'Active chats')), (todayCalls, t('আজকের কল', 'Calls today'))].indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(n(metric.$1), style: TelemedTheme.of(context).textTheme.titleLarge?.copyWith(color: i == 0 ? c.error : c.primary, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4), Text(metric.$2, style: TelemedTheme.of(context).textTheme.labelSmall),
          ]))),
        ],
      ]),
      const SizedBox(height: 16),
      Text(t('নতুন অনুরোধ', 'New requests'), style: title),
      const SizedBox(height: 8),
      if (requests.isEmpty) Text(t('নতুন অনুরোধ নেই', 'No new requests')),
      for (final r in requests) ...[
        panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(backgroundColor: c.primaryContainer, foregroundColor: c.onPrimaryContainer,
              child: Text((r['peerName']?.toString().characters.firstOrNull ?? '?'))),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['peerName']?.toString() ?? t('গ্রাহক', 'Customer'), style: title),
              Text([r['intakeAnimalType'], r['intakeAge'], r['intakeProblemType']].whereType<Object>().join(' · '),
                style: TelemedTheme.of(context).textTheme.bodySmall),
            ])),
            if (r['respondBy'] is String) _Deadline(date: DateTime.tryParse(r['respondBy']), english: english),
          ]),
          if (r['intakeProblem'] != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(r['intakeProblem'].toString())),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: busy ? null : () => onDetails(r), child: Text(t('বিস্তারিত', 'Details')))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton(onPressed: busy ? null : () => onAccept(r), child: Text(t('গ্রহণ', 'Accept')))),
          ]),
        ])),
        const SizedBox(height: 8),
      ],
      const SizedBox(height: 8),
      Text(t('করণীয়', 'To do'), style: title),
      const SizedBox(height: 8),
      if (tasks.isEmpty) Text(t('কোনো কাজ নেই', 'No tasks')),
      if (tasks.isNotEmpty) panel(Column(children: [
        for (final task in tasks) ListTile(contentPadding: EdgeInsets.zero,
          title: Text(task['label']?.toString() ?? ''), subtitle: Text(task['name']?.toString() ?? ''),
          trailing: const Icon(Icons.chevron_right), onTap: onTask == null ? null : () => onTask!(task)),
      ])),
    ]));
  }
}

class _Deadline extends StatelessWidget {
  const _Deadline({required this.date, required this.english});
  final DateTime? date;
  final bool english;
  @override
  Widget build(BuildContext context) {
    final seconds = (date?.difference(DateTime.now()).inSeconds ?? 0).clamp(0, 359999);
    var label = '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    if (!english) label = label.replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
    final c = Theme.of(context).colorScheme;
    return Chip(visualDensity: VisualDensity.compact, backgroundColor: c.errorContainer,
      avatar: Icon(Icons.schedule, size: 16, color: c.onErrorContainer), label: Text(label, style: TextStyle(color: c.onErrorContainer)));
  }
}
