import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import 'doctor_schedule.dart';

import 'package:telemed_mobile/telemed_mobile.dart';

Future<void> startTelemedicineCall(
  BuildContext context,
  PartnerApi api,
  String consultationId,
  bool english, {
  bool video = true,
}) => startTelemedCall(
  context,
  request: api.telemedRequest,
  download: api.telemedDownload,
  english: english,
  consultationId: consultationId,
  video: video,
);

class PartnerTelemedicine extends StatefulWidget {
  const PartnerTelemedicine({
    super.key,
    required this.api,
    required this.english,
  });
  final PartnerApi api;
  final bool english;
  @override
  State<PartnerTelemedicine> createState() => _PartnerTelemedicineState();
}

class _PartnerTelemedicineState extends State<PartnerTelemedicine> {
  List<Json> incoming = [], consultations = [], calls = [];
  bool loading = true, working = false, fetching = false;
  int selectedSection = 0;
  String? error;
  String? callError;
  Timer? timer;
  String t(String bn, String en) => widget.english ? en : bn;
  Future<Json> api(String method, String path, [Json? body]) =>
      widget.api.request(method, '/api/telemed$path', body: body);
  List<Json> rows(Json data, String key) =>
      (data[key] as List? ?? []).whereType<Map>().map(Json.from).toList();
  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!working) load(quiet: true);
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> load({bool quiet = false}) async {
    if (fetching) return;
    fetching = true;
    if (mounted && !quiet) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final data = await Future.wait([
        api('GET', '/instant/incoming'),
        api('GET', '/instant/mine?role=doctor'),
      ]);
      List<Json> incomingCalls = [];
      String? callsFailure;
      try {
        incomingCalls = rows(await api('GET', '/calls/incoming'), 'calls');
      } catch (_) {
        callsFailure = t(
          'কলের তথ্য পাওয়া যাচ্ছে না।',
          'Call information is unavailable.',
        );
      }
      if (mounted) {
        setState(() {
          incoming = rows(data[0], 'consultations');
          consultations = rows(
            data[1],
            'consultations',
          ).where((c) => c['status'] == 'IN_PROGRESS').toList();
          calls = incomingCalls;
          callError = callsFailure;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('টেলিমেডিসিন পাওয়া যাচ্ছে না।', 'Telemedicine unavailable.'),
        );
      }
    } finally {
      fetching = false;
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> run(Future<void> Function() task) async {
    if (working) return;
    setState(() {
      working = true;
      error = null;
    });
    String? failure;
    try {
      await task();
    } catch (e) {
      failure = e is ApiFailure
          ? e.message
          : t('কাজটি সম্পন্ন হয়নি।', 'Could not complete the action.');
    } finally {
      if (mounted) {
        setState(() => working = false);
        await load();
        if (mounted && failure != null) setState(() => error = failure);
      }
    }
  }

  Future<void> join(String id, {required bool video}) async {
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TelemedCallPage(
          request: widget.api.telemedRequest,
          download: widget.api.telemedDownload,
          english: widget.english,
          callId: id,
          video: video,
          accepted: true,
        ),
      ),
    );
  }

  Future<void> start(String consultationId, {bool video = true}) =>
      startTelemedicineCall(
        context,
        widget.api,
        consultationId,
        widget.english,
        video: video,
      );

  Future<void> acceptAndCall(String id, {required bool video}) =>
      acceptInstantAndCall(
        context,
        request: widget.api.telemedRequest,
        download: widget.api.telemedDownload,
        english: widget.english,
        consultationId: id,
        video: video,
      );

  Future<void> acceptChat(String id) => acceptInstantAndChat(
    context,
    request: widget.api.telemedRequest,
    download: widget.api.telemedDownload,
    english: widget.english,
    consultationId: id,
  );

  Future<void> respond(String id, bool accept) async {
    await api('POST', '/calls/$id/respond', {'accept': accept});
    if (accept) {
      final call = calls.where((c) => c['id'] == id).firstOrNull;
      await join(id, video: call?['mode'] == 'VIDEO');
    }
  }

  Future<void> confirmDecline(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('অনুরোধ প্রত্যাখ্যান করবেন?', 'Decline this request?')),
        content: Text(
          t(
            'গ্রাহকের অর্থ ফেরতের প্রক্রিয়া শুরু হবে।',
            'This will initiate the customer refund.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('প্রত্যাখ্যান', 'Decline')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await run(() async {
        await api('POST', '/instant/consultations/$id/decline');
      });
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: load,
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          t('টেলিমেডিসিন', 'Telemedicine'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        Text(
          t(
            'অনুরোধ, সেশন ও সময়সূচি পরিচালনা করুন।',
            'Manage requests, sessions and appointments.',
          ),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (index, section) in [
              (Icons.dashboard_outlined, t('সারসংক্ষেপ', 'Overview')),
              (Icons.notifications_active_outlined, t('অনুরোধ', 'Requests')),
              (Icons.forum_outlined, t('সেশন', 'Sessions')),
              (Icons.calendar_month_outlined, t('সময়সূচি', 'Schedule')),
            ].indexed)
              ChoiceChip(
                avatar: Icon(section.$1, size: 18),
                label: Text(section.$2),
                selected: selectedSection == index,
                onSelected: (_) => setState(() => selectedSection = index),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (selectedSection == 0 || selectedSection == 2)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TelemedInbox(
                  request: widget.api.telemedRequest,
                  download: widget.api.telemedDownload,
                  english: widget.english,
                  isDoctor: true,
                  mediaBaseUrl: widget.api.baseUrl,
                ),
              ),
            ),
            icon: const Icon(Icons.forum_outlined),
            label: Text(
              t('বার্তা ও সেশন ইতিহাস', 'Messages and session history'),
            ),
          ),
        if (selectedSection == 3)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => DoctorSchedulePage(
                  api: widget.api,
                  english: widget.english,
                ),
              ),
            ),
            icon: const Icon(Icons.edit_calendar_outlined),
            label: Text(
              t('সাপ্তাহিক সময়সূচি সম্পাদনা', 'Edit weekly schedule'),
            ),
          ),
        if (selectedSection == 0 || selectedSection == 3)
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => TelemedAppointmentsPage(
                  request: widget.api.telemedRequest,
                  download: widget.api.telemedDownload,
                  english: widget.english,
                  isDoctor: true,
                ),
              ),
            ),
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(
              t('নির্ধারিত অ্যাপয়েন্টমেন্ট', 'Scheduled appointments'),
            ),
          ),
        if (loading || working) const LinearProgressIndicator(),
        if (callError != null && (selectedSection == 0 || selectedSection == 2))
          ListTile(
            title: Text(callError!),
            trailing: IconButton(
              onPressed: () => load(),
              icon: const Icon(Icons.refresh),
            ),
          ),
        if (error != null)
          Card(
            child: ListTile(
              title: Text(error!),
              trailing: IconButton(
                onPressed: () => load(),
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
        if (!loading &&
            selectedSection != 3 &&
            error == null &&
            (selectedSection == 2 || incoming.isEmpty) &&
            (selectedSection == 1 || (consultations.isEmpty && calls.isEmpty)))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              t(
                'এখন কোনো টেলিমেডিসিন অনুরোধ নেই।',
                'No telemedicine requests right now.',
              ),
            ),
          ),
        if (selectedSection == 0 || selectedSection == 2)
          for (final c in calls)
            Card(
              child: ListTile(
                leading: Icon(
                  c['mode'] == 'VIDEO'
                      ? Icons.video_call_outlined
                      : Icons.call_outlined,
                ),
                title: Text(
                  (c['peer'] as Map?)?['name']?.toString() ??
                      t('আসন্ন ভিডিও কল', 'Incoming video call'),
                ),
                trailing: IconButton(
                  onPressed: working
                      ? null
                      : () => run(() => respond(c['id'] as String, true)),
                  tooltip: t('কল গ্রহণ', 'Accept call'),
                  icon: const Icon(Icons.call),
                ),
                subtitle: TextButton(
                  onPressed: working
                      ? null
                      : () => run(() => respond(c['id'] as String, false)),
                  child: Text(t('প্রত্যাখ্যান', 'Decline')),
                ),
              ),
            ),
        if (selectedSection == 0 || selectedSection == 1)
          for (final c in incoming)
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.notifications_active_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            t(
                              'জরুরি পরামর্শের অনুরোধ',
                              'Emergency consultation request',
                            ),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      c['peerName']?.toString() ?? t('গ্রাহক', 'Customer'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if ((c['intakeAnimalType']?.toString() ?? '').isNotEmpty)
                      Text(c['intakeAnimalType'].toString()),
                    if ((c['intakeProblem']?.toString() ?? '').isNotEmpty)
                      Text(c['intakeProblem'].toString()),
                    if (c['respondBy'] is String)
                      TelemedResponseCountdown(
                        deadline: DateTime.tryParse(c['respondBy'] as String),
                        english: widget.english,
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: working
                              ? null
                              : () => run(() => acceptChat(c['id'] as String)),
                          icon: const Icon(Icons.chat_outlined),
                          label: Text(t('গ্রহণ ও চ্যাট', 'Accept and chat')),
                        ),
                        OutlinedButton.icon(
                          onPressed: working
                              ? null
                              : () => run(
                                  () => acceptAndCall(
                                    c['id'] as String,
                                    video: false,
                                  ),
                                ),
                          icon: const Icon(Icons.call_outlined),
                          label: Text(
                            t('গ্রহণ ও অডিও কল', 'Accept and audio call'),
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: working
                              ? null
                              : () => run(
                                  () => acceptAndCall(
                                    c['id'] as String,
                                    video: true,
                                  ),
                                ),
                          icon: const Icon(Icons.videocam_outlined),
                          label: Text(
                            t('গ্রহণ ও ভিডিও কল', 'Accept and video call'),
                          ),
                        ),
                        TextButton(
                          onPressed: working
                              ? null
                              : () => confirmDecline(c['id'] as String),
                          child: Text(t('প্রত্যাখ্যান', 'Decline')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        if (selectedSection == 0 || selectedSection == 2)
          for (final c in consultations)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (c['peerName']?.toString().trim() ?? '').isNotEmpty
                          ? c['peerName'].toString()
                          : t('চলমান পরামর্শ', 'Active consultation'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if ((c['intakeProblem']?.toString().trim() ?? '')
                        .isNotEmpty)
                      Text(c['intakeProblem'].toString()),
                    const SizedBox(height: 8),
                    Wrap(
                      children: [
                        IconButton(
                          onPressed: working
                              ? null
                              : () => run(
                                  () => openConsultationChat(
                                    context,
                                    request: widget.api.telemedRequest,
                                    download: widget.api.telemedDownload,
                                    english: widget.english,
                                    consultationId: c['id'] as String,
                                  ),
                                ),
                          tooltip: t('চ্যাট খুলুন', 'Open chat'),
                          icon: const Icon(Icons.chat_outlined),
                        ),
                        IconButton(
                          onPressed: working
                              ? null
                              : () => run(
                                  () => start(c['id'] as String, video: false),
                                ),
                          tooltip: t('অডিও কল শুরু', 'Start audio call'),
                          icon: const Icon(Icons.call_outlined),
                        ),
                        IconButton(
                          onPressed: working
                              ? null
                              : () => run(() => start(c['id'] as String)),
                          tooltip: t('ভিডিও কল শুরু', 'Start video call'),
                          icon: const Icon(Icons.videocam),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
    ),
  );
}
