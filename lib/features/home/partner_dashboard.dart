import 'dart:async';

import 'package:telemed_mobile/telemed_mobile.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';
import '../../core/location/doctor_location_sync.dart';
import '../../core/presence/presence_service.dart';
import '../auth/partner_video_call.dart';
import '../payouts/payouts_page.dart';
import '../packages/partner_package_page.dart';
import '../packages/partner_traffic_page.dart';
import '../semen_company/semen_company_page.dart';
import '../auth/animal_artwork.dart';
import '../auth/doctor_verification_page.dart';
import 'partner_telemedicine.dart';
import '../free_zone/partner_free_zone.dart';
import 'partner_bookings.dart';
import 'doctor_schedule.dart';
import 'partner_readiness_page.dart';
import '../technician/shell/technician_shell.dart';
import '../technician/theme/technician_theme.dart';
import '../community/community_api.dart';
import '../community/screens/community_screen.dart';

class PartnerDashboard extends StatefulWidget {
  const PartnerDashboard({
    super.key,
    required this.api,
    required this.summary,
    required this.english,
    required this.openSection,
    required this.openDocuments,
    required this.openAccount,
    required this.signOut,
    required this.changeLanguage,
    this.resumePreparation = false,
    this.onPreparationResumed,
  });
  final PartnerApi api;
  final Json summary;
  final bool english;
  final Future<void> Function(String section) openSection;
  final void Function([String? type]) openDocuments;
  final VoidCallback openAccount, signOut, changeLanguage;
  final bool resumePreparation;
  final VoidCallback? onPreparationResumed;
  @override
  State<PartnerDashboard> createState() => _PartnerDashboardState();
}

class _PartnerDashboardState extends State<PartnerDashboard>
    with WidgetsBindingObserver {
  void handlePushNotification() {
    final id = TelemedPush.openNotificationId.value;
    if (!mounted || id == null) return;
    TelemedPush.openNotificationId.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        openPraniNotification(
          context: context,
          id: id,
          english: widget.english,
          fetch: (id) => widget.api.request(
            'GET',
            '/api/mobile/partner/notifications/${Uri.encodeComponent(id)}',
          ),
          markRead: (id) async {
            await widget.api.request(
              'POST',
              '/api/mobile/partner/notifications/${Uri.encodeComponent(id)}/read',
            );
            if (mounted) await load();
          },
        ),
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  int index = 0;
  Json metrics = {}, availability = {}, services = {};

  bool loading = true, changing = false;
  String? error;
  Timer? timer;
  DateTime? lastHeartbeat;
  bool foreground = true, polling = false;
  int incomingCount = 0;
  bool get hasProfile => (widget.summary['profiles'] as List? ?? []).isNotEmpty;
  String t(String bn, String en) => widget.english ? en : bn;
  Future<Json> get(String path) =>
      widget.api.request('GET', '/api/mobile/partner$path');
  @override
  void initState() {
    super.initState();
    TelemedPush.openNotificationId.addListener(handlePushNotification);
    handlePushNotification();
    WidgetsBinding.instance.addObserver(this);
    load();
    syncLocation();
    if (widget.resumePreparation) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        widget.onPreparationResumed?.call();
        await load();
        if (mounted) await preparation();
      });
    }
    timer = Timer.periodic(const Duration(seconds: 10), (_) => tick());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) {
      syncLocation();
      tick();
    }
  }

  Future<void> syncLocation() async {
    if (!hasProfile || widget.summary['primaryRole'] != 'DOCTOR') return;
    try {
      await DoctorLocationSync(widget.api).syncOnOpen();
    } catch (_) {
      // A failed foreground fix must not block the dashboard.
    }
  }

  Future<void> tick() async {
    if (!foreground || polling || availability['online'] != true) return;
    polling = true;
    try {
      final seconds =
          (availability['heartbeatIntervalSec'] as num?)?.toInt() ?? 40;
      if (lastHeartbeat == null ||
          DateTime.now().difference(lastHeartbeat!).inSeconds >= seconds) {
        await widget.api.request(
          'POST',
          '/api/mobile/partner/availability/heartbeat',
        );
        lastHeartbeat = DateTime.now();
      }
      if (widget.summary['primaryRole'] == 'DOCTOR' && index != 2) {
        final data = await widget.api.request(
          'GET',
          '/api/telemed/instant/incoming',
        );
        if (mounted) {
          setState(
            () => incomingCount = (data['consultations'] as List? ?? []).length,
          );
        }
      }
    } catch (_) {
      // The next tick retries transient network failures.
    } finally {
      polling = false;
    }
  }

  @override
  void dispose() {
    TelemedPush.openNotificationId.removeListener(handlePushNotification);
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> load() async {
    if (!hasProfile) {
      if (mounted) setState(() => loading = false);
      return;
    }
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      final current = await get('/availability');
      final serviceSetup = widget.summary['primaryRole'] == 'DOCTOR'
          ? await get('/services')
          : <String, dynamic>{};
      if (mounted) {
        setState(() {
          availability = current;
          services = serviceSetup;
        });
      }
      if (current['online'] == true) {
        unawaited(PresenceService.start());
      }
      if (current['profileActive'] == true) {
        final overview = await get('/dashboard');
        if (mounted) setState(() => metrics = overview);
      } else if (mounted) {
        setState(() => metrics = {});
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('তথ্য আনা যায়নি।', 'Could not load dashboard.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  bool get _hasNoActiveOnlineService {
    final offerings = (services['offerings'] as List? ?? []).whereType<Map>();
    return !offerings.any((o) =>
        o['isActive'] == true && o['adminHidden'] != true &&
        o['approval'] == 'APPROVED' &&
        (o['mode'] == 'ONLINE_CONSULTATION' || o['mode'] == 'EMERGENCY_CALL' || o['mode'] == 'EMERGENCY'));
  }

  Future<void> online(bool value) async {
    if (changing) return;
    if (value && missingSteps.isNotEmpty) {
      await preparation();
      return;
    }
    setState(() {
      changing = true;
      error = null;
    });
    try {
      if (value) await PresenceService.requestPermissions();
      await widget.api.request(
        'PUT',
        '/api/mobile/partner/availability/online',
        body: {'online': value},
      );
      if (value) {
        await PresenceService.start();
      } else {
        await PresenceService.stop();
      }
      await load();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('স্ট্যাটাস বদলানো যায়নি।', 'Could not change availability.'),
        );
      }
    } finally {
      if (mounted) setState(() => changing = false);
    }
  }

  List<String> get missingSteps {
    final role = (availability['readiness'] as List? ?? [])
        .whereType<Map>()
        .where((r) => r['role'] == widget.summary['primaryRole'])
        .firstOrNull;
    return (role?['missing'] as List? ?? []).whereType<String>().toList();
  }

  Future<void> preparation() async {
    while (true) {
      if (!mounted) return;
      final code = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (pageContext) {
            final page = PartnerReadinessPage(
              english: widget.english,
              missing: missingSteps,
              open: (value) => Navigator.of(pageContext).pop(value),
            );
            // A breeding technician sees the same checklist on the workspace background, over its dark header.
            return widget.summary['primaryRole'] == 'AI_TECHNICIAN'
                ? TechnicianTheme(english: widget.english, child: page)
                : page;
          },
        ),
      );
      if (!mounted) return;
      if (code == null) {
        await load();
        return;
      }
      if (code.startsWith('DOCUMENT:')) {
        widget.openDocuments(code.substring(9));
        return;
      }
      if (code == 'VERIFICATION') {
        await verification();
      } else {
        final section = switch (code) {
          'PROFILE' => 'profile_bio',
          'AREA' => 'areas',
          'SERVICES' => 'services',
          _ => 'profile',
        };
        await widget.openSection(section);
      }
      if (!mounted) return;
      await load();
      if (error != null) return;
    }
  }

  List<String> get titles => [
    t('হোম', 'Home'),
    t('কাজ', 'Jobs'),
    t('ভিডিও', 'Video'),
    t('সেবা', 'Services'),
    t('প্রোফাইল', 'Profile'),
  ];
  static const icons = [
    Icons.dashboard_outlined,
    Icons.assignment_outlined,
    Icons.videocam_outlined,
    Icons.medical_services_outlined,
    Icons.person_outline,
  ];
  void select(int i) {
    Navigator.of(context).pop();
    setState(() => index = i);
  }

  void notifications() => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) =>
              PartnerNotifications(api: widget.api, english: widget.english),
        ),
      )
      .then((_) {
        if (mounted) load();
      });

  Future<void> verification() async {
    String? destination;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DoctorVerificationPage(
          api: widget.api,
          english: widget.english,
          openDocuments: () => destination = 'documents',
          openDocument: (type) => destination = 'document:$type',
          openSection: (section) => destination = section,
        ),
      ),
    );
    if (!mounted || destination == null) return;
    if (destination!.startsWith('document:')) {
      widget.openDocuments(destination!.substring(9));
    } else if (destination == 'documents') {
      widget.openDocuments();
    } else {
      await widget.openSection(destination!);
      if (mounted) await load();
    }
  }

  Widget link(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback action,
  ) => Card(
    child: ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: action,
    ),
  );
  Widget metric(IconData icon, String title, Object? value) => Expanded(
    child: Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              '${value ?? '—'}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(title, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    ),
  );
  Widget home() {
    final scheme = Theme.of(context).colorScheme;
    final name =
        metrics['displayName'] ??
        (widget.summary['user'] as Map?)?['name'] ??
        '';
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            t('আপনার কর্মক্ষেত্র', 'Your workspace'),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(name.toString(), style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 20),
          if (!hasProfile)
            Card(
              child: ListTile(
                title: Text(
                  t(
                    'পেশাগত আবেদন শুরু করুন',
                    'Start your professional application',
                  ),
                ),
                subtitle: Text(
                  t(
                    'ভূমিকা বেছে প্রোফাইল ও সনদ জমা দিন।',
                    'Choose a role and submit your credentials.',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.openAccount,
              ),
            ),
          if (hasProfile && widget.summary['primaryRole'] == 'DOCTOR' && _hasNoActiveOnlineService)
            Card(
              color: scheme.errorContainer,
              child: ListTile(
                leading: Icon(Icons.warning_amber_outlined, color: scheme.onErrorContainer),
                title: Text(
                  t('কোনো প্রাণীর সেবা চালু নেই, বুকিং আসবে না', 'No animal service is active; bookings will not arrive'),
                  style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w700),
                ),
                trailing: Icon(Icons.chevron_right, color: scheme.onErrorContainer),
                onTap: () => widget.openSection('offerings'),
              ),
            ),
          if (hasProfile)
            Card(
              margin: const EdgeInsets.only(top: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              color: scheme.surfaceContainerHigh,
              child: SwitchListTile(
                title: Text(
                  availability['online'] == true
                      ? t('অনলাইন', 'Online')
                      : t('অফলাইন', 'Offline'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  t(
                    'অনলাইন হলে নতুন সেবার অনুরোধ পাবেন।',
                    'Go online to receive service requests.',
                  ),
                ),
                secondary: CircleAvatar(
                  backgroundColor: availability['online'] == true
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                  foregroundColor: availability['online'] == true
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  child: const Icon(Icons.wifi_tethering_outlined),
                ),
                value: availability['online'] == true,
                onChanged: loading || changing || error != null ? null : online,
              ),
            ),
          if (hasProfile)
            for (final r
                in (availability['readiness'] as List? ?? []).whereType<Map>())
              if (r['role'] == widget.summary['primaryRole'] &&
                  r['ready'] != true)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.assignment_ind_outlined),
                    title: Text(
                      t('অনলাইন হওয়ার প্রস্তুতি বাকি', 'Setup needs attention'),
                    ),
                    subtitle: Text(
                      t(
                        'প্রোফাইল, সেবা ও যাচাইয়ের অবস্থা দেখুন।',
                        'Review your profile, services and verification.',
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: preparation,
                  ),
                ),
          if (loading || changing) const LinearProgressIndicator(),
          if (error != null)
            Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: scheme.error.withValues(alpha: .35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, color: scheme.onErrorContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(color: scheme.onErrorContainer),
                    ),
                  ),
                  IconButton(
                    onPressed: load,
                    icon: const Icon(Icons.refresh),
                    tooltip: t('আবার চেষ্টা', 'Retry'),
                  ),
                ],
              ),
            ),
          if (hasProfile) ...[
            const SizedBox(height: 16),
            Text(
              t('আজকের সংক্ষিপ্ত চিত্র', 'Activity overview'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            if (metrics.isNotEmpty)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    metric(
                      Icons.inbox_outlined,
                      t('নতুন কাজ', 'New jobs'),
                      metrics['newJobs'],
                    ),
                    const SizedBox(width: 8),
                    metric(
                      Icons.pending_actions_outlined,
                      t('চলমান', 'Active'),
                      metrics['activeJobs'],
                    ),
                    const SizedBox(width: 8),
                    metric(
                      Icons.account_balance_wallet_outlined,
                      t('আজ ৳', 'Today ৳'),
                      metrics['todayPayoutBdt'],
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            Text(
              t('দ্রুত অ্যাকশন', 'Quick actions'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.verified_user_outlined,
                t('যাচাইয়ের কেন্দ্র', 'Verification center'),
                t(
                  'নথি, যোগ্যতা ও কাজের অনুমোদন দেখুন',
                  'Review documents and practice permissions',
                ),
                verification,
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.volunteer_activism_outlined,
                t('ফ্রি জোন', 'Free Zone'),
                t(
                  'সময় ঠিক করে খামারিদের ফ্রি চিকিৎসা দিন',
                  'Open a time window and treat farmers for free',
                ),
                freeZone,
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.insights_outlined,
                t('ভিজিটর ও অনুরোধ', 'Visitors and requests'),
                t(
                  'কতজন দেখেছেন, ক্লিক করেছেন, কোন এলাকা থেকে',
                  'Who viewed and clicked, and from where',
                ),
                traffic,
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.workspace_premium_outlined,
                t('প্যাকেজ ও বিল', 'Package and bills'),
                t(
                  'মাসিক প্যাকেজ নিন ও তালিকায় থাকুন',
                  'Buy a monthly package and stay listed',
                ),
                packages,
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.schedule_outlined,
                t('পরামর্শের সময়সূচি', 'Consultation availability'),
                t(
                  'সাপ্তাহিক সময় ও জরুরি অনুরোধ',
                  'Weekly hours and instant requests',
                ),
                () => Navigator.of(context)
                    .push(
                      MaterialPageRoute<void>(
                        builder: (_) => DoctorSchedulePage(
                          api: widget.api,
                          english: widget.english,
                        ),
                      ),
                    )
                    .then((_) {
                      if (mounted) load();
                    }),
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.calendar_month_outlined,
                t('পরামর্শের অ্যাপয়েন্টমেন্ট', 'Consultation appointments'),
                t(
                  'নির্ধারিত সময় ও কলে যোগ দিন',
                  'Review times and join calls',
                ),
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TelemedAppointmentsPage(
                      request: widget.api.telemedRequest,
                      download: widget.api.telemedDownload,
                      english: widget.english,
                      isDoctor: true,
                      animalArtwork: (code) => AssetImage(
                        animalArtworkPath(speciesArtworkKey(code)),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR' ||
                widget.summary['primaryRole'] == 'AI_TECHNICIAN')
              link(
                Icons.account_balance_wallet_outlined,
                t('আয় ও ক্যাশ আউট', 'Earnings and cash-out'),
                t(
                  'পরের পেআউট, অ্যাকাউন্ট ও ইতিহাস',
                  'Next payout, accounts and history',
                ),
                () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PartnerPayoutsPage(
                      api: widget.api,
                      english: widget.english,
                    ),
                  ),
                ),
              ),
            if (widget.summary['primaryRole'] == 'DOCTOR')
              link(
                Icons.forum_outlined,
                t('বার্তা ও কল', 'Messages and calls'),
                t('কনসালটেশনের কথোপকথন', 'Consultation conversations'),
                messages,
              ),
            if (widget.summary['primaryRole'] == 'AI_TECHNICIAN')
              link(
                Icons.science_outlined,
                t('সেবা কোম্পানি', 'Semen companies'),
                t(
                  'আমন্ত্রণ, ডেলিভারি ও কোম্পানির স্টক',
                  'Invitations, deliveries and company stock',
                ),
                () => Navigator.of(context)
                    .push(
                      MaterialPageRoute<void>(
                        builder: (_) => SemenCompanyPage(
                          api: widget.api,
                          english: widget.english,
                        ),
                      ),
                    )
                    .then((_) {
                      if (mounted) load();
                    }),
              ),
            link(
              Icons.assignment_outlined,
              titles[1],
              t('অনুরোধ ও চলমান কাজ দেখুন', 'Review requests and active jobs'),
              () => setState(() => index = 1),
            ),
            link(
              Icons.verified_user_outlined,
              t('পরিচয় ও ডকুমেন্ট', 'Identity and documents'),
              t('যাচাইয়ের অবস্থা দেখুন', 'Review verification status'),
              widget.openDocuments,
            ),
            link(
              Icons.person_outline,
              titles[4],
              t('পেশাগত তথ্য আপডেট করুন', 'Update professional details'),
              () => setState(() => index = 4),
            ),
          ],
        ],
      ),
    );
  }

  void packages() => PartnerPackagePage.open(
    context,
    api: widget.api,
    english: widget.english,
  );

  void traffic() => PartnerTrafficPage.open(
    context,
    api: widget.api,
    english: widget.english,
  );

  /// ফ্রি জোন: open a timed window and treat waiting farmers for free.
  void freeZone() => PartnerFreeZonePage.open(
    context,
    api: widget.api,
    english: widget.english,
  );

  void messages() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TelemedInbox(
        request: widget.api.telemedRequest,
        download: widget.api.telemedDownload,
        userId: (widget.summary['user'] as Map?)?['id']?.toString(),
        english: widget.english,
        isDoctor: widget.summary['primaryRole'] == 'DOCTOR',
        mediaBaseUrl: widget.api.baseUrl,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    // A technician gets the technician workspace instead of the partner dashboard: none of the doctor's bookings, calls
    // or readiness rows apply to them. Other roles fall through to the existing dashboard untouched.
    if (hasProfile && widget.summary['primaryRole'] == 'AI_TECHNICIAN') {
      return TechnicianShell(
        api: widget.api,
        summary: widget.summary,
        english: widget.english,
        onSignOut: () async => widget.signOut(),
        onOpenDocuments: () => widget.openDocuments(),
        onChangeLanguage: widget.changeLanguage,
      );
    }
    return TelemedCallMonitor(
    isDoctor: widget.summary['primaryRole'] == 'DOCTOR',
    enabled: hasProfile && widget.summary['primaryRole'] == 'DOCTOR',
    userId: (widget.summary['user'] as Map?)?['id']?.toString(),
    english: widget.english,
    request: widget.api.telemedRequest,
    download: widget.api.telemedDownload,
    mediaBaseUrl: widget.api.baseUrl,
    child: Scaffold(
      appBar: AppBar(
        title: Text(t('প্রাণী ডাক্তার', 'Prani Doctor')),
        actions: [
          IconButton(
            onPressed: notifications,
            tooltip: t('নোটিফিকেশন', 'Notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  t('পার্টনার মেনু', 'Partner menu'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              for (var i = 0; i < titles.length; i++)
                if (i == 3)
                  ExpansionTile(
                    leading: Icon(icons[i]),
                    title: Text(titles[i]),
                    initiallyExpanded: index == i,
                    children: [
                      for (final entry in {
                        'offerings': t('আমার চলমান সেবা', 'My services'),
                        if (widget.summary['primaryRole'] != 'HEALTH_WORKER')
                          'catalog': t('সেবা ক্যাটালগ', 'Service catalog'),
                        if (widget.summary['primaryRole'] == 'DOCTOR')
                          'approvals': t(
                            'প্রজাতির অনুমোদন',
                            'Species approvals',
                          ),
                        if (widget.summary['primaryRole'] == 'DOCTOR')
                          'emergency_approval': t(
                            'জরুরি সেবার অনুমোদন',
                            'Emergency approval',
                          ),
                        if (widget.summary['primaryRole'] == 'DOCTOR')
                          'service_controls': t(
                            'সেবা চালু / বন্ধ',
                            'Service availability',
                          ),
                        'areas': t('সেবার এলাকা', 'Service areas'),
                      }.entries)
                        ListTile(
                          contentPadding: const EdgeInsets.only(
                            left: 32,
                            right: 16,
                          ),
                          leading: const Icon(Icons.chevron_right),
                          title: Text(entry.value),
                          onTap: () {
                            Navigator.pop(context);
                            widget.openSection(entry.key);
                          },
                        ),
                    ],
                  )
                else
                  ListTile(
                    leading: Icon(icons[i]),
                    title: Text(titles[i]),
                    selected: index == i,
                    onTap: () => select(i),
                  ),
              const Divider(),
              if (widget.summary['primaryRole'] == 'DOCTOR')
                ListTile(
                  leading: const Icon(Icons.forum_outlined),
                  title: Text(t('বার্তা ও কল', 'Messages and calls')),
                  onTap: () {
                    Navigator.pop(context);
                    messages();
                  },
                ),
              if (widget.summary['primaryRole'] == 'DOCTOR') ...[
                ListTile(
                  leading: const Icon(Icons.volunteer_activism_outlined),
                  title: Text(t('ফ্রি জোন', 'Free Zone')),
                  onTap: () {
                    Navigator.pop(context);
                    freeZone();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.insights_outlined),
                  title: Text(t('ভিজিটর ও অনুরোধ', 'Visitors and requests')),
                  onTap: () {
                    Navigator.pop(context);
                    traffic();
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.workspace_premium_outlined),
                  title: Text(t('প্যাকেজ ও বিল', 'Package and bills')),
                  onTap: () {
                    Navigator.pop(context);
                    packages();
                  },
                ),
              ],
              // COMMUNITY BEGIN
              PartnerCommunityEntry(
                api: PartnerCommunityApi(widget.api),
                onOpen: () {
                  Navigator.pop(context);
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PartnerCommunityScreen(
                        api: PartnerCommunityApi(widget.api),
                      ),
                    ),
                  );
                },
              ),
              // COMMUNITY END
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(t('ডকুমেন্ট', 'Documents')),
                onTap: () {
                  Navigator.pop(context);
                  widget.openDocuments();
                },
              ),
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: Text(t('অ্যাকাউন্ট ও সেটিংস', 'Account and settings')),
                onTap: () {
                  Navigator.pop(context);
                  widget.openAccount();
                },
              ),
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(widget.english ? 'বাংলা' : 'English'),
                onTap: () {
                  Navigator.pop(context);
                  widget.changeLanguage();
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(t('লগআউট', 'Sign out')),
                onTap: () {
                  Navigator.pop(context);
                  widget.signOut();
                },
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: switch (index) {
              0 => home(),
              1 => PartnerBookings(api: widget.api, english: widget.english),
              2 when widget.summary['primaryRole'] == 'DOCTOR' =>
                PartnerTelemedicine(api: widget.api, english: widget.english),
              2 => PartnerJobList(
                api: widget.api,
                english: widget.english,
                video: true,
              ),
              _ => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    titles[index],
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  if (index == 3) ...[
                    link(
                      Icons.medical_services_outlined,
                      t('আমার চলমান সেবা', 'My services'),
                      t(
                        'ক্যাটালগ থেকে সেবা ও ফি পরিচালনা করুন',
                        'Manage catalog services and fees',
                      ),
                      () => widget.openSection('offerings'),
                    ),
                    if (widget.summary['primaryRole'] != 'HEALTH_WORKER')
                      link(
                        Icons.menu_book_outlined,
                        t('সেবা ক্যাটালগ', 'Service catalog'),
                        t(
                          'অনলাইন, হোম ভিজিট ও ক্লিনিক অনুযায়ী সেবা সাজান',
                          'Set up online, home visit and clinic services',
                        ),
                        () => widget.openSection('catalog'),
                      ),
                    if (widget.summary['primaryRole'] == 'DOCTOR')
                      link(
                        Icons.edit_calendar_outlined,
                        t('হোম ভিজিটের শিডিউল', 'Home visit schedule'),
                        t(
                          'কোন দিন কোন এলাকায় যাবেন ঠিক করুন',
                          'Plan which area you visit on which day',
                        ),
                        () => widget.openSection('home_plan'),
                      ),
                    if (widget.summary['primaryRole'] == 'DOCTOR')
                      link(
                        Icons.verified_outlined,
                        t('প্রজাতির অনুমোদন', 'Species approvals'),
                        t(
                          'আবেদন ও যাচাইয়ের অবস্থা',
                          'Applications and review status',
                        ),
                        () => widget.openSection('approvals'),
                      ),
                    if (widget.summary['primaryRole'] == 'DOCTOR')
                      link(
                        Icons.bolt_outlined,
                        t('জরুরি সেবার অনুমোদন', 'Emergency approval'),
                        t(
                          'জরুরি সেবার আবেদন ও যাচাই',
                          'Apply for and review emergency approval',
                        ),
                        () => widget.openSection('emergency_approval'),
                      ),
                    if (widget.summary['primaryRole'] == 'DOCTOR')
                      link(
                        Icons.tune,
                        t('সেবা চালু / বন্ধ', 'Service availability'),
                        t(
                          'সেবার প্রাপ্যতা পরিচালনা করুন',
                          'Manage service availability',
                        ),
                        () => widget.openSection('service_controls'),
                      ),
                    link(
                      Icons.location_on_outlined,
                      t('সেবার এলাকা', 'Service areas'),
                      t('জেলা ও সেবার অঞ্চল বাছুন', 'Choose service districts'),
                      () => widget.openSection('areas'),
                    ),
                  ] else ...[
                    link(
                      Icons.badge_outlined,
                      t('পেশাগত তথ্য', 'Professional details'),
                      t(
                        'বায়ো, কর্মস্থল ও শিক্ষা',
                        'Biography, workplace and education',
                      ),
                      () => widget.openSection('profile'),
                    ),
                    link(
                      Icons.folder_outlined,
                      t('পরিচয় ও সনদ', 'Identity and credentials'),
                      t(
                        'ডকুমেন্ট জমা ও যাচাই',
                        'Submit documents and review verification',
                      ),
                      widget.openDocuments,
                    ),
                    link(
                      Icons.settings_outlined,
                      t('অ্যাকাউন্ট', 'Account'),
                      t(
                        'আবেদন ও অ্যাকাউন্টের অবস্থা',
                        'Applications and account status',
                      ),
                      widget.openAccount,
                    ),
                  ],
                ],
              ),
            },
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: [
          for (var i = 0; i < titles.length; i++)
            NavigationDestination(
              icon: i == 2 && incomingCount > 0
                  ? Badge(label: Text('$incomingCount'), child: Icon(icons[i]))
                  : Icon(icons[i]),
              label: titles[i],
            ),
        ],
      ),
    ),
    );
  }
}

class PartnerNotifications extends StatefulWidget {
  const PartnerNotifications({
    super.key,
    required this.api,
    required this.english,
  });
  final PartnerApi api;
  final bool english;
  @override
  State<PartnerNotifications> createState() => _PartnerNotificationsState();
}

class _PartnerNotificationsState extends State<PartnerNotifications>
    with WidgetsBindingObserver {
  List<Json> items = [];
  bool loading = true;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    TelemedPush.inboxRevision.addListener(refreshInbox);
    load();
  }

  void refreshInbox() {
    if (mounted && !loading) load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refreshInbox();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    TelemedPush.inboxRevision.removeListener(refreshInbox);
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
      final d = await widget.api.request(
        'GET',
        '/api/mobile/partner/notifications',
      );
      if (mounted) {
        setState(
          () => items = (d['items'] as List? ?? [])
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
              : t('তথ্য আনা যায়নি।', 'Could not load notifications.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> readAll() async {
    try {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/notifications/read-all',
      );
      await load();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('হালনাগাদ হয়নি।', 'Could not update.'),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(t('নোটিফিকেশন', 'Notifications')),
      actions: [
        IconButton(
          onPressed: loading ? null : readAll,
          tooltip: t('সব পড়া হয়েছে', 'Mark all read'),
          icon: const Icon(Icons.done_all),
        ),
      ],
    ),
    body: Column(
      children: [
        TelemedNotificationSettingsTile(
          request: widget.api.telemedRequest,
          english: widget.english,
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
              ? Center(
                  child: TextButton(onPressed: load, child: Text(error!)),
                )
              : items.isEmpty
              ? Center(
                  child: Text(
                    t('কোনো নোটিফিকেশন নেই।', 'No notifications yet.'),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: load,
                  child: ListView(
                    children: [
                      for (final raw in items)
                        PraniNotificationTile(
                          item: PraniNotification.fromJson(raw),
                          english: widget.english,
                          onOpen: () async {
                            final n = PraniNotification.fromJson(raw);
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => PraniNotificationDetail(
                                  item: n,
                                  english: widget.english,
                                ),
                              ),
                            );
                            if (!mounted || n.read || n.id.isEmpty) return;
                            try {
                              await widget.api.request(
                                'POST',
                                '/api/mobile/partner/notifications/${Uri.encodeComponent(n.id)}/read',
                              );
                              if (mounted) await load();
                            } catch (_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      t(
                                        'পড়া হিসেবে চিহ্নিত করা যায়নি।',
                                        'Could not mark as read.',
                                      ),
                                    ),
                                  ),
                                );
                              }
                            }
                          },
                        ),
                    ],
                  ),
                ),
        ),
      ],
    ),
  );
}
