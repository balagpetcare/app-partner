import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

class DoctorSchedulePage extends StatefulWidget {
  const DoctorSchedulePage({
    super.key,
    required this.api,
    required this.english,
  });
  final PartnerApi api;
  final bool english;
  @override
  State<DoctorSchedulePage> createState() => _DoctorSchedulePageState();
}

class _DoctorSchedulePageState extends State<DoctorSchedulePage> {
  static const bnDays = [
    'রবিবার',
    'সোমবার',
    'মঙ্গলবার',
    'বুধবার',
    'বৃহস্পতিবার',
    'শুক্রবার',
    'শনিবার',
  ];
  static const enDays = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];
  final ranges = List.generate(7, (_) => <List<int>>[]);
  bool loading = true, saving = false, emergency = false, canEmergency = false;
  bool loaded = false;
  bool acceptsOnline = false, acceptsEmergency = false;
  final onlineFee = TextEditingController(),
      emergencyFee = TextEditingController();
  String? error, notice;
  String t(String bn, String en) => widget.english ? en : bn;
  Future<Json> request(String method, String path, [Json? body]) => widget.api
      .request(method, '/api/mobile/partner/availability$path', body: body);
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    onlineFee.dispose();
    emergencyFee.dispose();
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
        request('GET', ''),
        widget.api.request('GET', '/api/mobile/partner/services'),
      ]);
      final data = results[0];
      final fees = results[1]['fees'] as Map? ?? {};
      if (!mounted) return;
      setState(() {
        for (final day in ranges) {
          day.clear();
        }
        for (final s in (data['slots'] as List? ?? []).whereType<Map>()) {
          final day = s['weekday'] as int;
          if (day >= 0 && day < 7) {
            ranges[day].add([s['startMinute'] as int, s['endMinute'] as int]);
          }
        }
        emergency = data['emergencyEnabled'] == true;
        canEmergency = data['canDoEmergency'] == true;
        acceptsOnline = fees['acceptsOnlineConsultation'] == true;
        acceptsEmergency = fees['acceptsEmergency'] == true;
        onlineFee.text = fees['onlineFeeBdt']?.toString() ?? '';
        emergencyFee.text = fees['emergencyFeeBdt']?.toString() ?? '';
        loaded = true;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'সময়সূচি পাওয়া যাচ্ছে না।',
            'Could not load availability.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String time(int minute) {
    if (minute == 1440) return '24:00';
    return '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  }

  Future<void> pick(int day, int index, int side) async {
    final current = ranges[day][index][side] % 1440;
    final value = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (value == null || !mounted) return;
    final minutes = value.hour * 60 + value.minute;
    setState(() {
      ranges[day][index][side] = side == 1 && minutes == 0 ? 1440 : minutes;
      notice = null;
    });
  }

  Future<void> save() async {
    for (final day in ranges) {
      final sorted = [...day]..sort((a, b) => a[0].compareTo(b[0]));
      for (var i = 0; i < sorted.length; i++) {
        if (sorted[i][1] - sorted[i][0] < 20 ||
            (i > 0 && sorted[i][0] < sorted[i - 1][1])) {
          setState(
            () => error = t(
              'প্রতি সময়সীমা অন্তত ২০ মিনিট দিন এবং সময়ের ওভারল্যাপ এড়ান।',
              'Each range must be at least 20 minutes and must not overlap.',
            ),
          );
          return;
        }
      }
    }
    setState(() {
      saving = true;
      error = null;
      notice = null;
    });
    try {
      await request('PUT', '/schedule', {
        'slots': [
          for (var d = 0; d < 7; d++)
            for (final r in ranges[d])
              {'weekday': d, 'startMinute': r[0], 'endMinute': r[1]},
        ],
      });
      if (mounted) {
        setState(
          () => notice = t(
            'সাপ্তাহিক সময়সূচি সংরক্ষিত হয়েছে।',
            'Weekly hours saved.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'সময়সূচি সংরক্ষণ করা যায়নি।',
            'Could not save weekly hours.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> toggleEmergency(bool value) async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await request('PUT', '/emergency', {'enabled': value});
      if (mounted) setState(() => emergency = value);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'জরুরি সেবার সেটিং পরিবর্তন করা যায়নি।',
            'Could not update emergency availability.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> saveFees() async {
    final online = double.tryParse(onlineFee.text.trim());
    final urgent = double.tryParse(emergencyFee.text.trim());
    if ((acceptsOnline && (online == null || online <= 0)) ||
        (acceptsEmergency && (urgent == null || urgent <= 0)) ||
        (onlineFee.text.trim().isNotEmpty && (online == null || online < 0)) ||
        (emergencyFee.text.trim().isNotEmpty &&
            (urgent == null || urgent < 0))) {
      setState(
        () => error = t(
          'চালু সেবার জন্য সঠিক ফি দিন।',
          'Enter a valid fee for each enabled service.',
        ),
      );
      return;
    }
    setState(() {
      saving = true;
      error = null;
      notice = null;
    });
    try {
      await widget.api.request(
        'PUT',
        '/api/mobile/partner/doctor/fees',
        body: {
          'acceptsOnlineConsultation': acceptsOnline,
          'acceptsEmergency': acceptsEmergency,
          'onlineFeeBdt': online,
          'emergencyFeeBdt': urgent,
        },
      );
      if (mounted) {
        setState(
          () => notice = t(
            'পরামর্শের সেটিংস সংরক্ষিত হয়েছে।',
            'Consultation settings saved.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'সেটিংস সংরক্ষণ করা যায়নি।',
            'Could not save consultation settings.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(t('পরামর্শের সময়সূচি', 'Consultation availability')),
    ),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : !loaded
        ? Center(
            child: TextButton.icon(
              onPressed: load,
              icon: const Icon(Icons.refresh),
              label: Text(error ?? t('আবার চেষ্টা করুন', 'Retry')),
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ExpansionTile(
                  initiallyExpanded: true,
                  leading: const Icon(Icons.tune_outlined),
                  title: Text(
                    t('পরামর্শের ধরন ও ফি', 'Consultation options and fees'),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      title: Text(
                        t(
                          'নির্ধারিত অনলাইন পরামর্শ',
                          'Scheduled online consultation',
                        ),
                      ),
                      value: acceptsOnline,
                      onChanged: saving
                          ? null
                          : (v) => setState(() => acceptsOnline = v),
                    ),
                    TextField(
                      controller: onlineFee,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: t('নিয়মিত ফি (৳)', 'Regular fee (BDT)'),
                      ),
                    ),
                    SwitchListTile(
                      title: Text(
                        t(
                          'জরুরি পরামর্শের সেবা',
                          'Offer instant consultations',
                        ),
                      ),
                      subtitle: Text(
                        t(
                          'অনলাইন থাকলে জরুরি কলের অনুরোধ নিতে পারবেন।',
                          'Receive urgent call requests while online.',
                        ),
                      ),
                      value: acceptsEmergency,
                      onChanged: saving
                          ? null
                          : (v) => setState(() => acceptsEmergency = v),
                    ),
                    TextField(
                      controller: emergencyFee,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: t('জরুরি ফি (৳)', 'Instant fee (BDT)'),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: saving ? null : saveFees,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(t('সেটিংস সংরক্ষণ', 'Save settings')),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                t('সাপ্তাহিক খোলা থাকার সময়', 'Weekly opening hours'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                t(
                  'বাংলাদেশ সময়ে খোলা থাকার সময় দিন। রোগীরা ২০ মিনিটের স্লট বাছতে পারবেন।',
                  'Set your hours in Bangladesh time. Clients can choose 20-minute slots.',
                ),
              ),
              Card(
                child: SwitchListTile(
                  title: Text(
                    t('জরুরি অনুরোধ গ্রহণ', 'Accept instant requests'),
                  ),
                  subtitle: Text(
                    t(
                      'অনলাইন থাকলে জরুরি অনুরোধ পাবেন।',
                      'Requests arrive while you are online.',
                    ),
                  ),
                  value: emergency,
                  onChanged: saving || !canEmergency || !acceptsEmergency
                      ? null
                      : toggleEmergency,
                ),
              ),
              for (var day = 0; day < 7; day++)
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text((widget.english ? enDays : bnDays)[day]),
                        value: ranges[day].isNotEmpty,
                        onChanged: saving
                            ? null
                            : (v) => setState(() {
                                if (v) {
                                  ranges[day].add([540, 1020]);
                                } else {
                                  ranges[day].clear();
                                }
                                notice = null;
                              }),
                      ),
                      for (var i = 0; i < ranges[day].length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            children: [
                              TextButton(
                                onPressed: saving
                                    ? null
                                    : () => pick(day, i, 0),
                                child: Text(time(ranges[day][i][0])),
                              ),
                              const Text('–'),
                              TextButton(
                                onPressed: saving
                                    ? null
                                    : () => pick(day, i, 1),
                                child: Text(time(ranges[day][i][1])),
                              ),
                              IconButton(
                                onPressed: saving
                                    ? null
                                    : () => setState(
                                        () => ranges[day].removeAt(i),
                                      ),
                                tooltip: t('সময়সীমা সরান', 'Remove range'),
                                icon: const Icon(Icons.delete_outline),
                              ),
                            ],
                          ),
                        ),
                      if (ranges[day].isNotEmpty && ranges[day].length < 4)
                        TextButton.icon(
                          onPressed: saving
                              ? null
                              : () => setState(
                                  () => ranges[day].add([1020, 1080]),
                                ),
                          icon: const Icon(Icons.add),
                          label: Text(t('আরও সময়সীমা', 'Add range')),
                        ),
                      if (ranges[day].isNotEmpty)
                        TextButton(
                          onPressed: saving
                              ? null
                              : () => setState(() {
                                  final copy = ranges[day]
                                      .map((r) => [...r])
                                      .toList();
                                  for (var d = 0; d < 7; d++) {
                                    if (d != day) {
                                      ranges[d]
                                        ..clear()
                                        ..addAll(copy.map((r) => [...r]));
                                    }
                                  }
                                  notice = t(
                                    'সব দিনে সময় কপি হয়েছে। সংরক্ষণ করুন।',
                                    'Hours copied to all days. Save to apply.',
                                  );
                                }),
                          child: Text(
                            t('সব দিনে কপি করুন', 'Copy to all days'),
                          ),
                        ),
                    ],
                  ),
                ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (notice != null) Text(notice!),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: saving ? null : save,
                child: Text(t('সময়সূচি সংরক্ষণ', 'Save weekly hours')),
              ),
              if (saving) const LinearProgressIndicator(),
            ],
          ),
  );
}
