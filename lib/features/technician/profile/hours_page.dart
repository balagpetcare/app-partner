/// D04 — weekly working hours.
///
/// The server stores whole weeks: seven possible days, each with up to a few slots. Saving replaces the week, so the
/// screen builds the full list from the switches on screen rather than patching a day at a time. Weekday 0 is Sunday,
/// which is how the server counts it, so the row order here runs Sunday-first to match what it will store.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_buttons.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianHoursPage extends StatefulWidget {
  const TechnicianHoursPage({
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
  State<TechnicianHoursPage> createState() => _TechnicianHoursPageState();
}

/// One weekday's worth of hours as the screen edits it: whether it is worked, and the single window it covers.
class _Day {
  _Day({required this.weekday});

  /// Server weekday: 0 is Sunday.
  final int weekday;
  bool on = false;
  int startMinute = 8 * 60;
  int endMinute = 18 * 60;
}

class _TechnicianHoursPageState extends State<TechnicianHoursPage> {
  final List<_Day> _days = [for (var day = 0; day < 7; day++) _Day(weekday: day)];

  bool _online = false;
  bool _emergency = false;
  bool _canDoEmergency = false;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final rows = await widget.api.schedule();
      final availability = await widget.api.partner.request(
        'GET',
        '/api/mobile/partner/availability',
      );
      if (!mounted) return;
      for (final day in _days) {
        day.on = false;
        day.startMinute = 8 * 60;
        day.endMinute = 18 * 60;
      }
      for (final row in rows) {
        final weekday = intOf(row['weekday']);
        if (weekday < 0 || weekday > 6) continue;
        final day = _days[weekday];
        // More than one slot on a day is legal on the wire but not editable here, so the earliest window is what the
        // screen shows; saving rewrites the day to that one window.
        if (day.on) {
          day.startMinute = day.startMinute < intOf(row['startMinute'])
              ? day.startMinute
              : intOf(row['startMinute']);
          day.endMinute = day.endMinute > intOf(row['endMinute'])
              ? day.endMinute
              : intOf(row['endMinute']);
          continue;
        }
        day.on = true;
        day.startMinute = intOf(row['startMinute']);
        day.endMinute = intOf(row['endMinute']);
      }
      setState(() {
        _online = availability['online'] == true;
        _emergency = availability['emergencyEnabled'] == true;
        _canDoEmergency = availability['canDoEmergency'] != false;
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

  Future<void> _saveSchedule() async {
    final slots = <Json>[
      for (final day in _days)
        if (day.on && day.endMinute > day.startMinute)
          {
            'weekday': day.weekday,
            'startMinute': day.startMinute,
            'endMinute': day.endMinute,
          },
    ];
    setState(() => _busy = true);
    try {
      await widget.api.partner.request(
        'PUT',
        '/api/mobile/partner/availability/schedule',
        body: {'slots': slots},
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('সময়সূচি সংরক্ষণ হয়েছে।', 'Schedule saved.'))),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.errors.of(error).text(widget.english))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setOnline(bool next) async {
    setState(() => _busy = true);
    try {
      final online = await widget.api.setOnlineWithBreak(next);
      if (!mounted) return;
      setState(() => _online = online);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.errors.of(error).text(widget.english))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setEmergency(bool next) async {
    setState(() => _busy = true);
    try {
      await widget.api.updateSettings(acceptsEmergency: next);
      if (!mounted) return;
      setState(() => _emergency = next);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.errors.of(error).text(widget.english))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(int index, {required bool start}) async {
    final day = _days[index];
    final current = start ? day.startMinute : day.endMinute;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final minute = picked.hour * 60 + picked.minute;
      if (start) {
        day.startMinute = minute;
        if (day.endMinute <= minute) day.endMinute = (minute + 60).clamp(60, 1440);
      } else {
        day.endMinute = minute == 0 ? 1440 : minute;
        if (day.endMinute <= day.startMinute) day.startMinute = (day.endMinute - 60).clamp(0, 1380);
      }
    });
  }

  /// Minutes since midnight as a wall clock, in Bengali digits when the screen is Bengali.
  String _clock(int minute) {
    final safe = minute.clamp(0, 1440);
    final hour24 = safe == 1440 ? 24 : safe ~/ 60;
    final hour = hour24 % 12 == 0 ? 12 : hour24 % 12;
    final padded = (safe % 60).toString().padLeft(2, '0');
    final suffix = hour24 < 12
        ? t('সকাল', 'AM')
        : hour24 < 17
        ? t('দুপুর', 'PM')
        : hour24 < 19
        ? t('বিকাল', 'PM')
        : t('রাত', 'PM');
    return '$suffix ${widget.format.digits('$hour')}:${widget.format.digits(padded)}';
  }

  String _dayName(int weekday) {
    const bn = ['রবিবার', 'সোমবার', 'মঙ্গলবার', 'বুধবার', 'বৃহস্পতিবার', 'শুক্রবার', 'শনিবার'];
    const en = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
    return widget.english ? en[weekday] : bn[weekday];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          t('কাজের সময়', 'Working hours'),
          style: TechnicianText.section.copyWith(color: theme.colorScheme.onSurface),
        ),
      ),
      body: _loading
          ? const Padding(
              padding: EdgeInsets.all(TelemedTokens.spaceLG),
              child: TechnicianLoadingList(rows: 5),
            )
          : _error != null
          ? ListView(
              padding: const EdgeInsets.all(TelemedTokens.spaceLG),
              children: [
                TechnicianErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(
                TelemedTokens.spaceLG,
                TelemedTokens.spaceMD,
                TelemedTokens.spaceLG,
                TelemedTokens.spaceXXL,
              ),
              children: [
                TechnicianCard(
                  child: TechnicianSwitchRow(
                    title: _online ? t('এখন অনলাইন', 'Online now') : t('এখন অফলাইন', 'Offline now'),
                    caption: _online
                        ? t('নতুন অনুরোধ পাবেন', 'You will receive new requests')
                        : t('নতুন অনুরোধ পাবেন না', 'New requests are paused'),
                    value: _online,
                    busy: _busy,
                    onChanged: _setOnline,
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('জরুরি ডাক', 'Emergency calls')),
                TechnicianCard(
                  child: TechnicianSwitchRow(
                    title: _emergency
                        ? t('জরুরি ডাক চালু', 'Emergency calls on')
                        : t('জরুরি ডাক বন্ধ', 'Emergency calls off'),
                    caption: _canDoEmergency
                        ? t('খামারি জরুরি হিসেবে ডাকতে পারবেন', 'Farmers can mark a call urgent')
                        : t(
                            'অনুমোদনের পর জরুরি ডাক চালু করা যাবে',
                            'Emergency calls open once your profile is approved',
                          ),
                    value: _emergency,
                    busy: _busy,
                    onChanged: _canDoEmergency ? _setEmergency : (_) {},
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceLG),
                TechnicianSectionTitle(t('সপ্তাহের সময়সূচি', 'Weekly schedule')),                TechnicianCard(
                  child: Column(
                    children: [
                      for (var i = 0; i < _days.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: theme.dividerColor),
                        _dayRow(theme, i),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: TelemedTokens.spaceMD),
                TechnicianNotice(
                  text: t(
                    'সময়সূচির বাইরে অনুরোধ এলে খামারি জানতে পারবেন যে আপনি এখন কাজ করছেন না।',
                    'Outside these hours farmers can see that you are not working.',
                  ),
                  tone: NoticeTone.info,
                  icon: Icons.schedule_outlined,
                ),
              ],
            ),
      bottomNavigationBar: _loading || _error != null
          ? null
          : TechnicianBottomBar(
              primary: TechnicianPrimaryButton(
                label: t('সময়সূচি সংরক্ষণ করুন', 'Save schedule'),
                busy: _busy,
                onPressed: _saveSchedule,
              ),
            ),
    );
  }

  Widget _dayRow(ThemeData theme, int index) {
    final day = _days[index];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: TelemedTokens.spaceSM),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _dayName(day.weekday),
                  style: TechnicianText.form.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              Switch(
                value: day.on,
                onChanged: (next) => setState(() => day.on = next),
              ),
            ],
          ),
          if (day.on)
            Padding(
              padding: const EdgeInsets.only(top: TelemedTokens.spaceSM),
              child: Row(
                children: [
                  Expanded(
                    child: _timeButton(theme, _clock(day.startMinute), () => _pick(index, start: true)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: TelemedTokens.spaceSM),
                    child: Text('—', style: TechnicianText.form.copyWith(color: theme.hintColor)),
                  ),
                  Expanded(
                    child: _timeButton(theme, _clock(day.endMinute), () => _pick(index, start: false)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _timeButton(ThemeData theme, String label, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 12),
        side: BorderSide(color: theme.dividerColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      child: Text(label, style: TechnicianText.form.copyWith(color: theme.colorScheme.onSurface)),
    );
  }
}
