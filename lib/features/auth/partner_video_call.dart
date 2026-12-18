import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

class PartnerJobList extends StatefulWidget {
  const PartnerJobList({
    super.key,
    required this.api,
    required this.english,
    this.video = false,
  });
  final PartnerApi api;
  final bool english, video;
  @override
  State<PartnerJobList> createState() => _PartnerJobListState();
}

class _PartnerJobListState extends State<PartnerJobList> {
  String tab = 'new';
  List<Json> jobs = [];
  bool loading = true;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() {
    super.initState();
    if (widget.video) tab = 'active';
    load();
  }

  Future<void> load() async {
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/jobs?tab=$tab',
      );
      if (mounted) {
        setState(
          () => jobs = (data['jobs'] as List? ?? [])
              .whereType<Map>()
              .map(Json.from)
              .toList(),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('কাজ আনা যায়নি।', 'Could not load jobs.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void detail(Json job) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PartnerJobDetail(
          api: widget.api,
          job: job,
          english: widget.english,
        ),
      ),
    );
    if (mounted) load();
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.video
        ? jobs.where((j) => j['canCall'] == true).toList()
        : jobs;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              widget.video
                  ? t('ভিডিও পরামর্শ', 'Video consultations')
                  : t('কাজের তালিকা', 'Job list'),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
        ),
        if (!widget.video)
          Wrap(
            spacing: 8,
            children: [
              for (final entry in {
                'new': t('নতুন', 'New'),
                'active': t('চলমান', 'Active'),
                'done': t('সম্পন্ন', 'Done'),
              }.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: tab == entry.key,
                  onSelected: (_) {
                    if (tab != entry.key) {
                      tab = entry.key;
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
                      if (visible.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            widget.video
                                ? t(
                                    'কলের জন্য গ্রহণ করা কোনো কাজ নেই।',
                                    'No accepted jobs are available for calls.',
                                  )
                                : t(
                                    'এই বিভাগে কোনো কাজ নেই।',
                                    'No jobs in this category.',
                                  ),
                          ),
                        ),
                      for (final job in visible)
                        Card(
                          child: ListTile(
                            leading: Icon(
                              widget.video
                                  ? Icons.videocam_outlined
                                  : Icons.assignment_outlined,
                            ),
                            title: Text(job['serviceType']?.toString() ?? ''),
                            subtitle: Text(
                              '${job['customerName'] ?? ''} · ${job['status'] ?? ''}',
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => detail(job),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class PartnerJobDetail extends StatefulWidget {
  const PartnerJobDetail({
    super.key,
    required this.api,
    required this.job,
    required this.english,
  });
  final PartnerApi api;
  final Json job;
  final bool english;
  @override
  State<PartnerJobDetail> createState() => _PartnerJobDetailState();
}

class _PartnerJobDetailState extends State<PartnerJobDetail> {
  bool busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  Future<void> action(String action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/jobs/${widget.job['id']}/action',
        body: {'action': action},
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('কাজটি বদলানো যায়নি।', 'Could not update job.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> call() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final credentials = await widget.api.request(
        'POST',
        '/api/mobile/partner/jobs/${widget.job['id']}/call',
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PartnerVideoRoom(
            url: credentials['url'] as String,
            token: credentials['token'] as String,
            english: widget.english,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('কল শুরু করা যায়নি।', 'Could not start call.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('কাজের বিস্তারিত', 'Job details'))),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          widget.job['serviceType']?.toString() ?? '',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        for (final field in {
          'customerName': t('গ্রাহক', 'Customer'),
          'status': t('স্ট্যাটাস', 'Status'),
          'symptoms': t('লক্ষণ', 'Symptoms'),
          'description': t('বিবরণ', 'Description'),
          'location': t('স্থান', 'Location'),
        }.entries)
          if (widget.job[field.key] != null)
            ListTile(
              title: Text(field.value),
              subtitle: Text(widget.job[field.key].toString()),
            ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (widget.job['status'] == 'ASSIGNED') ...[
          FilledButton(
            onPressed: busy ? null : () => action('accept'),
            child: Text(t('গ্রহণ করুন', 'Accept')),
          ),
          TextButton(
            onPressed: busy ? null : () => action('reject'),
            child: Text(t('প্রত্যাখ্যান', 'Reject')),
          ),
        ],
        if (widget.job['status'] == 'ACCEPTED')
          OutlinedButton(
            onPressed: busy ? null : () => action('start'),
            child: Text(t('কাজ শুরু করুন', 'Start job')),
          ),
        if (widget.job['canCall'] == true)
          FilledButton.icon(
            onPressed: busy ? null : () => call(),
            icon: const Icon(Icons.videocam),
            label: Text(
              t(
                'ক্যামেরা ও মাইক চালু করে যোগ দিন',
                'Join with camera and microphone',
              ),
            ),
          ),
        if (busy) const LinearProgressIndicator(),
      ],
    ),
  );
}

class PartnerVideoRoom extends StatefulWidget {
  const PartnerVideoRoom({
    super.key,
    required this.url,
    required this.token,
    required this.english,
    this.onJoined,
  });
  final String url, token;
  final bool english;
  final Future<void> Function()? onJoined;
  @override
  State<PartnerVideoRoom> createState() => _PartnerVideoRoomState();
}

class _PartnerVideoRoomState extends State<PartnerVideoRoom> {
  final room = lk.Room();
  bool connected = false, mic = false, camera = false, busy = false;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() {
    super.initState();
    room.addListener(changed);
    connect();
  }

  void changed() {
    if (mounted) setState(() {});
  }

  Future<void> connect() async {
    try {
      await room.connect(widget.url, widget.token);
      await room.localParticipant?.setMicrophoneEnabled(true);
      await room.localParticipant?.setCameraEnabled(true);
      await widget.onJoined?.call();
      if (mounted) {
        setState(() {
          connected = true;
          mic = true;
          camera = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t(
            'কল সংযোগ বা ক্যামেরা/মাইকের অনুমতি পাওয়া যায়নি।',
            'Could not connect or access camera/microphone.',
          ),
        );
      }
      await room.disconnect();
    }
  }

  Future<void> toggle(bool isCamera) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (isCamera) {
        await room.localParticipant?.setCameraEnabled(!camera);
        camera = !camera;
      } else {
        await room.localParticipant?.setMicrophoneEnabled(!mic);
        mic = !mic;
      }
    } catch (_) {
      error = t('ডিভাইস বদলানো যায়নি।', 'Could not change device state.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    room.removeListener(changed);
    unawaited(room.disconnect().then((_) => room.dispose()));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final participants = <lk.Participant<lk.TrackPublication>>[
      if (room.localParticipant != null) room.localParticipant!,
      ...room.remoteParticipants.values,
    ];
    return Scaffold(
      appBar: AppBar(title: Text(t('ভিডিও কল', 'Video call'))),
      body: error != null
          ? Center(child: Text(error!))
          : !connected
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final p in participants)
                  Builder(
                    builder: (_) {
                      final pubs = p.videoTrackPublications.where(
                        (x) => !x.muted && x.track != null,
                      );
                      final track = pubs.isEmpty ? null : pubs.first.track;
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: AspectRatio(
                          aspectRatio: 4 / 3,
                          child: track is lk.VideoTrack
                              ? lk.VideoTrackRenderer(track)
                              : Center(
                                  child: Text(
                                    p.name.isEmpty ? p.identity : p.name,
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
                if (room.remoteParticipants.isEmpty)
                  Center(
                    child: Text(
                      t(
                        'অন্য অংশগ্রহণকারীর অপেক্ষায়',
                        'Waiting for the other participant',
                      ),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              onPressed: connected && !busy ? () => toggle(false) : null,
              tooltip: t('মাইক', 'Microphone'),
              icon: Icon(mic ? Icons.mic : Icons.mic_off),
            ),
            IconButton(
              onPressed: connected && !busy ? () => toggle(true) : null,
              tooltip: t('ক্যামেরা', 'Camera'),
              icon: Icon(camera ? Icons.videocam : Icons.videocam_off),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(t('কল শেষ', 'Leave call')),
            ),
          ],
        ),
      ),
    );
  }
}
