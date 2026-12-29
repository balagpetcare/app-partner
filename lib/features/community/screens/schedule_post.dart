import 'package:material_ui/material_ui.dart';

import '../community_widgets.dart';

/// Pick a publish date and time (design 13). Returns the chosen [DateTime] to
/// the caller; local time is converted to UTC when the post is created.
class CommunitySchedulePostScreen extends StatefulWidget {
  const CommunitySchedulePostScreen({super.key, this.initial});
  final DateTime? initial;

  @override
  State<CommunitySchedulePostScreen> createState() =>
      _CommunitySchedulePostScreenState();
}

class _CommunitySchedulePostScreenState extends State<CommunitySchedulePostScreen> {
  late DateTime _date;
  late DateTime _time;

  @override
  void initState() {
    super.initState();
    final base = (widget.initial ?? DateTime.now()).toLocal();
    _date = DateTime(base.year, base.month, base.day);
    _time = DateTime(2000, 1, 1, base.hour, base.minute);
  }

  DateTime get _combined => DateTime(
    _date.year,
    _date.month,
    _date.day,
    _time.hour,
    _time.minute,
  );

  static DateTime _quick(int days, int hour) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day + days, hour);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'প্রকাশের তারিখ বাছুন',
      cancelText: 'বাতিল',
      confirmText: 'ঠিক আছে',
    );
    if (picked != null && mounted) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _time.hour, minute: _time.minute),
      helpText: 'প্রকাশের সময় বাছুন',
      cancelText: 'বাতিল',
      confirmText: 'ঠিক আছে',
    );
    if (picked != null && mounted) {
      setState(() => _time = DateTime(2000, 1, 1, picked.hour, picked.minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = CommunityColors.of(context);
    return Scaffold(
      backgroundColor: colors.bg,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'সময় নির্ধারণ',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, days, hour) in const [
                ('আজ সন্ধ্যা ৬টা', 0, 18),
                ('আগামীকাল সকাল ৮টা', 1, 8),
                ('আগামীকাল সন্ধ্যা ৬টা', 1, 18),
              ])
                if (_quick(days, hour).isAfter(DateTime.now()))
                  CommunityChoiceChip(
                    label: label,
                    selected: _combined == _quick(days, hour),
                    onTap: () => setState(() {
                      final at = _quick(days, hour);
                      _date = DateTime(at.year, at.month, at.day);
                      _time = DateTime(2000, 1, 1, at.hour, at.minute);
                    }),
                  ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.line),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(CommunityIcons.calendar, color: colors.primary),
                    title: const Text('তারিখ'),
                    subtitle: Text(bnDate(_date)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _pickDate,
                  ),
                  Divider(height: 1, color: colors.line),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(CommunityIcons.clock, color: colors.primary),
                    title: const Text('সময়'),
                    subtitle: Text(bnTime(_combined)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _pickTime,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pop(_combined),
            icon: const Icon(Icons.check_rounded),
            label: const Text('সময় ঠিক করুন'),
            style: FilledButton.styleFrom(backgroundColor: colors.primary),
          ),
          const SizedBox(height: 8),
          Text(
            'বাংলাদেশ সময় অনুযায়ী পোস্টটি প্রকাশিত হবে।',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: colors.muted),
          ),
        ],
      ),
    );
  }
}
