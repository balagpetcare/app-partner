import 'package:material_ui/material_ui.dart';

import '../../core/location/doctor_location_sync.dart';
import '../../core/network/partner_api.dart';

String _radiusNumber(num value, bool english) {
  final text = value.round().toString();
  if (english) return text;
  return text.split('').map((c) => '০১২৩৪৫৬৭৮৯'[int.parse(c)]).join();
}

class DoctorServiceBaseCard extends StatefulWidget {
  const DoctorServiceBaseCard({
    super.key,
    required this.api,
    required this.english,
    required this.area,
  });
  final PartnerApi api;
  final bool english;
  final Json area;
  @override
  State<DoctorServiceBaseCard> createState() => _DoctorServiceBaseCardState();
}

class _DoctorServiceBaseCardState extends State<DoctorServiceBaseCard> {
  List<Json>? bases;
  Json? sync;
  bool failed = false, changing = false;
  String t(String bn, String en) => widget.english ? en : bn;
  String name(Map a) =>
      (widget.english ? a['name'] ?? a['nameBn'] : a['nameBn'] ?? a['name'])
          .toString();
  List<Map> get districts {
    final ids = <dynamic>{
      for (final a in (widget.area['selected'] as List? ?? []).whereType<Map>())
        if (a['type'] == 'DISTRICT')
          a['id'],
    };
    final catalog = (widget.area['districts'] as List? ?? []).whereType<Map>();
    if (catalog.isNotEmpty) {
      return catalog.where((a) => ids.contains(a['id'])).toList();
    }
    return (widget.area['selected'] as List? ?? [])
        .whereType<Map>()
        .where((a) => a['type'] == 'DISTRICT')
        .toList();
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!mounted) return;
    setState(() {
      failed = false;
    });
    try {
      final results = await Future.wait([
        widget.api.request('GET', '/api/mobile/partner/doctor/service-bases'),
        DoctorLocationSync(widget.api).settings(),
      ]);
      if (mounted) {
        setState(() {
          bases = (results[0]['items'] as List? ?? [])
              .whereType<Map>()
              .map(Json.from)
              .toList();
          sync = results[1];
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  Future<void> edit(Map district, Json? active) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DoctorRadiusPage(
          api: widget.api,
          english: widget.english,
          areaId: district['id'] as String,
          districtName: name(district),
          active: active,
        ),
      ),
    );
    if (mounted && saved == true) await load();
  }

  Future<void> toggle(bool value) async {
    setState(() => changing = true);
    try {
      await DoctorLocationSync(widget.api).enable(value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'অবস্থান সিঙ্ক করা যায়নি। অনুমতি ও সংযোগ পরীক্ষা করুন।',
                'Could not sync. Check permission and connection.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        await load();
        if (mounted) setState(() => changing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.travel_explore,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  t('হোম ভিজিটের সেবার পরিসর', 'Home visit coverage'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            t(
              'প্রতিটি জেলার জন্য নিজের ভিত্তি অবস্থান থেকে সেবার দূরত্ব নির্ধারণ করুন। সর্বোচ্চ ৫০ কিমি।',
              'Set a service distance from your base in each district, up to 50 km.',
            ),
          ),
          const SizedBox(height: 12),
          if (failed) ...[
            Text(t('সেটিংস লোড করা যায়নি।', 'Could not load settings.')),
            TextButton(
              onPressed: load,
              child: Text(t('আবার চেষ্টা করুন', 'Retry')),
            ),
          ] else if (bases == null)
            const LinearProgressIndicator(),
          if (bases != null && districts.isEmpty)
            Text(
              t(
                'প্রথমে সেবার এলাকা থেকে পুরো জেলা নির্বাচন করুন।',
                'Select an entire district in Service areas first.',
              ),
            ),
          for (final district in districts)
            Builder(
              builder: (context) {
                final entries = (bases ?? <Json>[]).where(
                  (b) => b['areaId'] == district['id'],
                );
                final pending = entries
                    .where((b) => b['status'] == 'PENDING_VERIFICATION')
                    .firstOrNull;
                final active = entries
                    .where((b) => b['status'] == 'ACTIVE')
                    .firstOrNull;
                final latest = entries.firstOrNull;
                final radius = active?['radiusKm'] is num
                    ? _radiusNumber(active!['radiusKm'] as num, widget.english)
                    : '';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name(district),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            pending != null
                                ? t('অনুমোদনের অপেক্ষায়', 'Awaiting approval')
                                : active != null
                                ? '$radius ${t('কিমি · অনুমোদিত', 'km · approved')}'
                                : latest?['status'] == 'REJECTED'
                                ? t('প্রত্যাখ্যাত', 'Rejected')
                                : t('সেটআপ বাকি', 'Setup needed'),
                          ),
                          if (latest?['reviewNote'] != null)
                            Text(latest!['reviewNote'].toString()),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: bases == null || pending != null
                                  ? null
                                  : () => edit(district, active),
                              icon: Icon(
                                active == null
                                    ? Icons.add_location_alt_outlined
                                    : Icons.edit_outlined,
                              ),
                              label: Text(
                                active == null
                                    ? t('সেটআপ', 'Set up')
                                    : t('পরিবর্তন', 'Edit'),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          if ((bases ?? []).any(
            (b) => b['areaId'] == null && b['status'] == 'ACTIVE',
          ))
            Text(
              t(
                'আগের অনুমোদিত ভিত্তি আছে। জেলা অনুযায়ী নতুন সেটআপ দিন।',
                'A legacy base exists. Set up district coverage to replace it.',
              ),
            ),
          const Divider(height: 28),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t('অ্যাপে অবস্থান সিঙ্ক', 'Sync location on app open')),
            subtitle: Text(
              t(
                'সম্মতি দিলে অ্যাপ খোলা বা ফিরে আসার সময় বর্তমান অবস্থান পাঠানো হবে। ব্যাকগ্রাউন্ডে নয়।',
                'With consent, your current location is sent when you open or return to the app. No background tracking.',
              ),
            ),
            value: sync?['enabled'] == true,
            onChanged:
                changing ||
                    sync == null ||
                    (sync?['active'] != true && sync?['enabled'] != true)
                ? null
                : toggle,
          ),
        ],
      ),
    ),
  );
}

class DoctorRadiusPage extends StatefulWidget {
  const DoctorRadiusPage({
    super.key,
    required this.api,
    required this.english,
    required this.areaId,
    required this.districtName,
    this.active,
  });
  final PartnerApi api;
  final bool english;
  final String areaId, districtName;
  final Json? active;
  @override
  State<DoctorRadiusPage> createState() => _DoctorRadiusPageState();
}

class _DoctorRadiusPageState extends State<DoctorRadiusPage> {
  late double radius = ((widget.active?['radiusKm'] as num?)?.toDouble() ?? 10)
      .clamp(1, 50)
      .toDouble();
  Json? point;
  bool consent = false, busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  String number(double n) {
    return _radiusNumber(n, widget.english);
  }

  Future<void> locate() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final p = await DoctorLocationSync(widget.api).capture(prompt: true);
      if (mounted) setState(() => point = p);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'অবস্থান পাওয়া যায়নি। লোকেশন অনুমতি ও GPS পরীক্ষা করুন।',
            'Location unavailable. Check permission and GPS.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() async {
    if (!consent || (point == null && widget.active == null)) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/doctor/service-bases',
        body: {
          'areaId': widget.areaId,
          'radiusKm': radius.round(),
          'consent': true,
          if (point != null) ...{
            'latitude': point!['lat'],
            'longitude': point!['lng'],
          } else
            'baseId': widget.active!['id'],
        },
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'আবেদন পাঠানো যায়নি। আবার চেষ্টা করুন।',
            'Could not submit. Please retry.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('সেবার পরিসর', 'Service coverage'))),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                widget.districtName,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                t(
                  'এই জেলার জন্য আপনি কত দূর পর্যন্ত হোম ভিজিট করবেন তা বেছে নিন।',
                  'Choose how far you will travel for home visits in this district.',
                ),
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.radar,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              t('সেবার ব্যাসার্ধ', 'Service radius'),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${number(radius)} ${t('কিমি', 'km')}',
                        style: Theme.of(context).textTheme.headlineLarge
                            ?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                      Slider(
                        min: 1,
                        max: 50,
                        divisions: 49,
                        value: radius,
                        label: '${number(radius)} ${t('কিমি', 'km')}',
                        semanticFormatterCallback: (v) =>
                            '${number(v)} ${t('কিমি', 'km')}',
                        onChanged: busy
                            ? null
                            : (v) => setState(() => radius = v),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(' ${number(1)} ${t('কিমি', 'km')}'),
                          Text('${number(50)} ${t('কিমি', 'km')}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('ভিত্তি অবস্থান', 'Service base'),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        t(
                          'নির্বাচিত জেলায় যে জায়গা থেকে সেবা দেবেন সেখানে গিয়ে অবস্থান নিন।',
                          'Capture the location while at your service base in the selected district.',
                        ),
                      ),
                      if (point != null || widget.active != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            point != null
                                ? t('অবস্থান নেওয়া হয়েছে', 'Location captured')
                                : t(
                                    'অনুমোদিত ভিত্তি ব্যবহার হবে',
                                    'Approved base will be used',
                                  ),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: busy ? null : locate,
                        icon: const Icon(Icons.my_location),
                        label: Text(
                          t('বর্তমান অবস্থান নিন', 'Capture current location'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: consent,
                onChanged: busy
                    ? null
                    : (v) => setState(() => consent = v ?? false),
                title: Text(
                  t(
                    'সেবা মেলাতে এই ব্যক্তিগত ভিত্তি অবস্থান সংরক্ষণে সম্মত আছি।',
                    'I consent to storing this private base for service matching.',
                  ),
                ),
              ),
              Text(
                t(
                  'পরিবর্তন প্রশাসকের অনুমোদনের পর কার্যকর হবে।',
                  'Changes take effect after administrator approval.',
                ),
              ),
              if (error != null)
                Text(
                  error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed:
                    busy || !consent || (point == null && widget.active == null)
                    ? null
                    : submit,
                child: busy
                    ? const CircularProgressIndicator()
                    : Text(t('যাচাইয়ের জন্য পাঠান', 'Submit for review')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
