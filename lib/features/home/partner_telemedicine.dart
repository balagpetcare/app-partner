import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../../core/presence/presence_service.dart';
import '../auth/animal_artwork.dart';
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
  List<Json> tasks = [];
  bool loading = true, working = false, fetching = false;
  bool? online;
  int selectedSection = 0;
  String? error;
  String? callError;
  final search = TextEditingController();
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
    search.dispose();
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
      bool? currentOnline;
      try {
        final presence = await widget.api.request('GET', '/api/mobile/partner/availability');
        currentOnline = presence['online'] == true;
      } catch (_) {}
      List<Json> incomingCalls = [];
      String? callsFailure;
      try {
        incomingCalls = rows(await api('GET', '/calls/incoming'), 'calls');
      } catch (e) {
        callsFailure =
            friendlyTelemedError(e, widget.english) ??
            t(
              'কলের তথ্য পাওয়া যাচ্ছে না।',
              'Call information is unavailable.',
            );
      }
      final active = rows(data[1], 'consultations').where((c) => c['status'] == 'IN_PROGRESS').toList();
      final pending = await Future.wait(active.take(20).map((c) async {
        try {
          final state = await api('GET', '/service/${c['id']}/state');
          if (state['canComplete'] == true && state['latestPrescription'] == null) {
            return <String, dynamic>{'id': c['id'], 'label': t('প্রেসক্রিপশন বাকি', 'Prescription pending'),
              'name': c['peerName'] ?? c['intakeAnimalType'] ?? ''};
          }
        } catch (_) {}
        return null;
      }));
      if (mounted) {
        setState(() {
          incoming = rows(data[0], 'consultations');
          online = currentOnline;
          consultations = rows(
            data[1],
            'consultations',
          ).where((c) => c['status'] == 'IN_PROGRESS').toList();
          calls = incomingCalls;
          tasks = pending.whereType<Json>().toList();
          callError = callsFailure;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              friendlyTelemedError(e, widget.english) ??
              (e is ApiFailure
                  ? e.message
                  : t(
                      'টেলিমেডিসিন পাওয়া যাচ্ছে না।',
                      'Telemedicine unavailable.',
                    )),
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
      failure =
          friendlyTelemedError(e, widget.english) ??
          (e is ApiFailure
              ? e.message
              : t('কাজটি সম্পন্ন হয়নি।', 'Could not complete the action.'));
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

  Future<void> openQuestionForm(
    String consultationId, {
    String? speciesCode,
    String? speciesLabel,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TelemedQuestionnaireBuilderPage(
          request: widget.api.telemedRequest,
          english: widget.english,
          consultationId: consultationId,
          speciesCode: speciesCode,
          speciesLabel: speciesLabel,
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

  Future<void> setOnline(bool value) => run(() async {
    if (value) await PresenceService.requestPermissions();
    await widget.api.request('PUT', '/api/mobile/partner/availability/online', body: {'online': value});
    if (value) { await PresenceService.start(); } else { await PresenceService.stop(); }
  });

  Future<void> requestDetails(Json row) async {
    final id = row['id'] as String;
    final action = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (route) =>
      TelemedDoctorRequestDetail(english: widget.english, request: row,
        onVideo: () => Navigator.pop(route, 'video'), onChat: () => Navigator.pop(route, 'chat'),
        onDecline: () => Navigator.pop(route, 'decline'))));
    if (!mounted) return;
    if (action == 'video') await run(() => acceptAndCall(id, video: true));
    if (action == 'chat') await run(() => acceptChat(id));
    if (action == 'decline') await confirmDecline(id);
  }

  @override
  Widget build(BuildContext context) {
    if (selectedSection == 0 && !loading && error == null) {
      return RefreshIndicator(onRefresh: load, child: TelemedDoctorDashboard(
        english: widget.english, online: online == true, busy: working || online == null,
        requests: incoming, activeCount: consultations.length,
        tasks: tasks,
        onTask: (r) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TelemedPrescriptionPage(
          request: widget.api.telemedRequest, english: widget.english, consultationId: r['id'] as String))),
        onOnline: setOnline, onDetails: requestDetails,
        onSection: (i) => setState(() => selectedSection = i),
        onInbox: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => TelemedInbox(
          request: widget.api.telemedRequest, download: widget.api.telemedDownload,
          english: widget.english, isDoctor: true, mediaBaseUrl: widget.api.baseUrl))),
        onAccept: (r) => run(() => acceptChat(r['id'] as String)),
      ));
    }
    return RefreshIndicator(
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
                showCheckmark: false,
                side: BorderSide(
                  color: selectedSection == index
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                ),
                shape: const StadiumBorder(),
                onSelected: (_) => setState(() => selectedSection = index),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SearchBar(
          controller: search,
          hintText: t('রোগীর নাম খুঁজুন', 'Search patient name'),
          leading: const Icon(Icons.search),
          trailing: [
            if (search.text.isNotEmpty)
              IconButton(
                tooltip: t('মুছুন', 'Clear'),
                onPressed: () => setState(() => search.clear()),
                icon: const Icon(Icons.clear),
              ),
          ],
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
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
        const SizedBox(height: 8),
        // R10: a doctor checks a sheet a patient shows them — their own, or one they are about to
        // consult on. The code opens the record only for a patient, the issuing doctor or an admin.
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => TelemedPrescriptionScan(
                request: widget.api.telemedRequest,
                english: widget.english,
              ),
            ),
          ),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(t('প্রেস্ক্রিপশন যাচাই', 'Verify prescription')),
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
                  animalArtwork: (code) =>
                      AssetImage(animalArtworkPath(speciesArtworkKey(code))),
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.error_outline,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    error!,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      height: 1.5,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('আবার চেষ্টা করুন', 'Refresh'),
                  onPressed: load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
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
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: Theme.of(context)
                              .colorScheme
                              .primaryContainer,
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .onPrimaryContainer,
                          child: Text(
                            (c['peerName']?.toString().trim() ?? '').isEmpty
                                ? '?'
                                : c['peerName']
                                      .toString()
                                      .trim()[0]
                                      .toUpperCase(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 22,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c['peerName']?.toString() ??
                                    t('গ্রাহক', 'Customer'),
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if ((c['intakeAnimalType']?.toString() ?? '')
                                      .isNotEmpty)
                                    Chip(
                                      label: Text(
                                        c['intakeAnimalType'].toString(),
                                      ),
                                    ),
                                  if ((c['intakeProblem']?.toString() ?? '')
                                      .isNotEmpty)
                                    Chip(
                                      label: Text(
                                        c['intakeProblem'].toString(),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (c['respondBy'] is String)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .tertiaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              child: TelemedResponseCountdown(
                                deadline: DateTime.tryParse(
                                  c['respondBy'] as String,
                                ),
                                english: widget.english,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: working
                                ? null
                                : () =>
                                      run(() => acceptChat(c['id'] as String)),
                            icon: const Icon(Icons.chat_outlined),
                            label: Text(t('চ্যাট', 'Chat')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: working
                                ? null
                                : () => run(
                                    () => acceptAndCall(
                                      c['id'] as String,
                                      video: false,
                                    ),
                                  ),
                            icon: const Icon(Icons.call_outlined),
                            label: Text(t('অডিও', 'Audio')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: working
                                ? null
                                : () => run(
                                    () => acceptAndCall(
                                      c['id'] as String,
                                      video: true,
                                    ),
                                  ),
                            icon: const Icon(Icons.videocam_outlined),
                            label: Text(t('ভিডিও', 'Video')),
                          ),
                        ),
                      ],
                    ),
                    Align(
                      alignment: Alignment.center,
                      child: TextButton(
                        onPressed: working
                            ? null
                            : () => confirmDecline(c['id'] as String),
                        child: Text(
                          t('অনুরোধ প্রত্যাখ্যান করুন', 'Decline request'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        if (selectedSection == 0 || selectedSection == 2)
          for (final c in consultations.where((c) {
            final query = search.text.trim().toLowerCase();
            return query.isEmpty ||
                (c['peerName']?.toString().toLowerCase().contains(query) ??
                    false);
          }))
            Card(
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: working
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
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primaryContainer,
                        foregroundColor: Theme.of(context)
                            .colorScheme
                            .onPrimaryContainer,
                        child: Text(
                          (c['peerName']?.toString().trim().isNotEmpty == true
                                  ? c['peerName'].toString().trim()[0]
                                  : '?')
                              .toUpperCase(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c['peerName']?.toString() ?? t('রোগী', 'Patient'),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                if ((c['intakeAnimalType']?.toString() ?? '')
                                    .isNotEmpty)
                                  Chip(
                                    label: Text(
                                      c['intakeAnimalType'].toString(),
                                    ),
                                  ),
                                if ((c['intakeProblem']?.toString() ?? '')
                                    .isNotEmpty)
                                  Chip(
                                    label: Text(c['intakeProblem'].toString()),
                                  ),
                              ],
                            ),
                            Text(
                              t(
                                'চলমান পরামর্শ · এখন',
                                'Active consultation · Now',
                              ),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.forum_outlined,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    ),
  );
  }
}
