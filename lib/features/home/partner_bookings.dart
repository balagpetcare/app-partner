import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

import '../../core/location/doctor_location_sync.dart';
import '../../core/network/partner_api.dart';
import 'partner_telemedicine.dart';

String bookingStatus(String? status, bool english) => switch (status) {
  'PENDING' => english ? 'Pending' : 'অপেক্ষমাণ',
  'ACCEPTED' => english ? 'Accepted' : 'গৃহীত',
  'ASSIGNED' => english ? 'Assigned' : 'নির্ধারিত',
  'IN_PROGRESS' => english ? 'In progress' : 'চলমান',
  'COMPLETED' => english ? 'Completed' : 'সম্পন্ন',
  'CANCELLED' => english ? 'Cancelled' : 'বাতিল',
  'REJECTED' => english ? 'Rejected' : 'প্রত্যাখ্যাত',
  _ => status ?? '',
};

class PartnerBookings extends StatefulWidget {
  const PartnerBookings({super.key, required this.api, required this.english});
  final PartnerApi api;
  final bool english;
  @override
  State<PartnerBookings> createState() => _PartnerBookingsState();
}

class _PartnerBookingsState extends State<PartnerBookings> {
  String scope = 'incoming';
  List<Json> bookings = [];
  bool loading = true;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    final requested = scope;
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/bookings?scope=$requested',
      );
      if (mounted && requested == scope) {
        setState(
          () => bookings = (data['bookings'] as List? ?? [])
              .whereType<Map>()
              .map(Json.from)
              .toList(),
        );
      }
    } catch (e) {
      if (mounted && requested == scope) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('কাজ আনা যায়নি।', 'Could not load bookings.'),
        );
      }
    } finally {
      if (mounted && requested == scope) setState(() => loading = false);
    }
  }

  Future<void> open(Json booking) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartnerBookingDetail(
          api: widget.api,
          english: widget.english,
          booking: booking,
        ),
      ),
    );
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            t('সেবার বুকিং', 'Service bookings'),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
      ),
      Wrap(
        spacing: 8,
        children: [
          for (final entry in {
            'incoming': t('নতুন', 'Incoming'),
            'upcoming': t('আসন্ন', 'Upcoming'),
            'history': t('ইতিহাস', 'History'),
          }.entries)
            ChoiceChip(
              label: Text(entry.value),
              selected: scope == entry.key,
              onSelected: (_) {
                if (scope != entry.key) {
                  scope = entry.key;
                  load();
                }
              },
            ),
        ],
      ),
      Expanded(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : error != null
            ? Center(
                child: TextButton(onPressed: load, child: Text(error!)),
              )
            : RefreshIndicator(
                onRefresh: load,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (bookings.isEmpty)
                      Text(
                        t(
                          'এই বিভাগে কোনো বুকিং নেই।',
                          'No bookings in this category.',
                        ),
                      ),
                    for (final b in bookings)
                      Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            foregroundColor: Theme.of(context)
                                .colorScheme
                                .onPrimaryContainer,
                            child: const Icon(Icons.event_note_outlined),
                          ),
                          title: Text(b['serviceTitle']?.toString() ?? ''),
                          subtitle: Text(
                            '${b['customerName'] ?? ''} · ${bookingStatus(b['status'] as String?, widget.english)}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => open(b),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    ],
  );
}

class PartnerBookingDetail extends StatefulWidget {
  const PartnerBookingDetail({
    super.key,
    required this.api,
    required this.english,
    required this.booking,
  });
  final PartnerApi api;
  final bool english;
  final Json booking;
  @override
  State<PartnerBookingDetail> createState() => _PartnerBookingDetailState();
}

class _PartnerBookingDetailState extends State<PartnerBookingDetail> {
  Timer? _locationTimer;
  bool busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  String get id => widget.booking['id'] as String;
  @override
  void initState() {
    super.initState();
    _syncBookingLocation();
    _locationTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _syncBookingLocation(),
    );
  }

  Future<void> _syncBookingLocation() async {
    if (!mounted ||
        ![
          'ACCEPTED',
          'ASSIGNED',
          'IN_PROGRESS',
        ].contains(widget.booking['status'])) {
      return;
    }
    try {
      await DoctorLocationSync(widget.api).syncBookingLocation(id);
    } catch (_) {
      // Location failure must not block booking actions.
    }
  }

  @override
  void dispose() {
    _locationTimer?.cancel();
    super.dispose();
  }

  Future<void> action(String name, [Json? body]) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/bookings/$id/$name',
        body: body,
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('কাজটি সম্পন্ন হয়নি।', 'Could not complete action.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> reject() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('বুকিং প্রত্যাখ্যান করবেন?', 'Reject booking?')),
        content: Text(
          t(
            'এতে গ্রাহকের অর্থ ফেরতের প্রক্রিয়া শুরু হতে পারে।',
            'This may initiate a refund to the customer.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('প্রত্যাখ্যান', 'Reject')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await action('reject');
  }

  Future<void> otp() async {
    String value = '';
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('গ্রাহকের কোড', 'Customer code')),
        content: TextField(
          keyboardType: TextInputType.number,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'OTP'),
          onChanged: (v) => value = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, value),
            child: Text(t('যাচাই', 'Verify')),
          ),
        ],
      ),
    );
    if (code != null && mounted) await action('verify-otp', {'otp': code});
  }

  Future<void> video() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await startTelemedicineCall(context, widget.api, id, widget.english);
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              friendlyTelemedError(e, widget.english) ??
              (e is ApiFailure
                  ? e.message
                  : t('কল শুরু করা যায়নি।', 'Could not start call.')),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    return Scaffold(
      appBar: AppBar(title: Text(t('বুকিংয়ের বিস্তারিত', 'Booking details'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            b['serviceTitle']?.toString() ?? '',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                children: [
                  for (final f in {
                    'customerName': t('গ্রাহক', 'Customer'),
                    'animalName': t('প্রাণী', 'Animal'),
                    'species': t('শ্রেণি', 'Species'),
                    'problem': t('সমস্যা', 'Problem'),
                    'status': t('স্ট্যাটাস', 'Status'),
                  }.entries)
                    if (b[f.key] != null)
                      ListTile(
                        leading: const CircleAvatar(
                          radius: 18,
                          child: Icon(Icons.info_outline, size: 18),
                        ),
                        title: Text(f.value),
                        subtitle: Text(
                          f.key == 'status'
                              ? bookingStatus(
                                  b['status'] as String?,
                                  widget.english,
                                )
                              : b[f.key].toString(),
                        ),
                      ),
                ],
              ),
            ),
          ),
          if (error != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.error
                      .withValues(alpha: .35),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline,
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (b['status'] == 'PENDING') ...[
            FilledButton(
              onPressed: busy ? null : () => action('confirm'),
              child: Text(t('কনফার্ম', 'Confirm')),
            ),
            TextButton(
              onPressed: busy ? null : reject,
              child: Text(t('প্রত্যাখ্যান', 'Reject')),
            ),
          ],
          if (b['status'] == 'ACCEPTED' || b['status'] == 'ASSIGNED')
            FilledButton(
              onPressed: busy ? null : () => action('start'),
              child: Text(t('সেবা শুরু', 'Start service')),
            ),
          if (b['status'] == 'IN_PROGRESS' &&
              [
                'ONLINE_CONSULTATION',
                'EMERGENCY_CALL',
              ].contains(b['deliveryMode']))
            FilledButton.icon(
              onPressed: busy ? null : video,
              icon: const Icon(Icons.videocam),
              label: Text(t('ভিডিও কলে যোগ দিন', 'Join video call')),
            ),
          if (b['status'] == 'IN_PROGRESS' && b['needsOtp'] == true)
            OutlinedButton(
              onPressed: busy ? null : otp,
              child: Text(t('গ্রাহকের কোড যাচাই', 'Verify customer code')),
            ),
          if (b['status'] == 'IN_PROGRESS' && b['needsOtp'] != true)
            OutlinedButton(
              onPressed: busy ? null : () => action('finish'),
              child: Text(t('সেবা সম্পন্ন', 'Finish service')),
            ),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    );
  }
}
