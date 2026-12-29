import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

import '../../core/network/partner_api.dart';
import '../otp/otp_dialog.dart';
import 'identity_capture.dart';
import 'partner_workspace.dart';
import 'password_reset_page.dart';
import 'photo_review.dart';
import 'partner_document_sections.dart';
import '../home/partner_dashboard.dart';
import '../technician/theme/technician_theme.dart';

class PartnerOnboarding extends StatefulWidget {
  const PartnerOnboarding({super.key, this.api});
  final PartnerApi? api;
  @override
  State<PartnerOnboarding> createState() => _PartnerOnboardingState();
}

class _PartnerOnboardingState extends State<PartnerOnboarding> {
  late final api = widget.api ?? PartnerApi();
  Json summary = {};
  List<Json> documents = [];
  String page = 'loading';
  String role = 'DOCTOR';
  String? error;
  bool busy = false;
  bool restoreFailed = false;
  bool english = false;
  bool docsFromDashboard = false;
  String? selectedDocument;
  String documentReturnPage = 'dashboard';
  bool resumePreparation = false;
  String t(String bn, String en) => english ? en : bn;
  String roleName(String r) => switch (r) {
    'DOCTOR' => t('ভেটেরিনারি ডাক্তার', 'Veterinarian'),
    'AI_TECHNICIAN' => t('প্রজনন কর্মী', 'Breeding technician'),
    _ => t('প্রাণী স্বাস্থ্যকর্মী', 'Animal Health Worker'),
  };

  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      if (await api.restore() && api.configured) {
        final s = await api.request('GET', '/api/mobile/partner/me');
        if (!mounted) return;
        setState(() {
          summary = s;
          page = 'dashboard';
        });
        return;
      }
    } catch (e) {
      if (!mounted) return;
      if (e is ApiFailure && (e.status == 401 || e.status == 403)) {
        await api.clearSession();
      } else {
        setState(() {
          page = 'login';
          restoreFailed = true;
          error = t(
            'সেশন যাচাই করা যায়নি। আবার চেষ্টা করুন।',
            'Could not verify the session. Please try again.',
          );
        });
        return;
      }
    }
    if (mounted) setState(() => page = 'login');
  }

  Future<void> retryRestore() async {
    if (busy) return;
    setState(() {
      page = 'loading';
      error = null;
      restoreFailed = false;
    });
    await restore();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (e is ApiFailure &&
          e.status == 401 &&
          page != 'login' &&
          page != 'register') {
        await api.clearSession();
        if (mounted) {
          setState(() {
            summary = {};
            documents = [];
            page = 'login';
            error = t(
              'সেশনের মেয়াদ শেষ। আবার লগইন করুন।',
              'Session expired. Please sign in again.',
            );
          });
        }
        return;
      }
      if (mounted) {
        setState(
          () => error = e is CaptureFailure
              ? e.message
              : e is ApiFailure
              ? switch (e.message) {
                  'Network unavailable' => t(
                    'নেটওয়ার্ক পাওয়া যাচ্ছে না।',
                    'Network unavailable.',
                  ),
                  'Connection timed out' => t(
                    'সংযোগের সময়সীমা শেষ হয়েছে।',
                    'Connection timed out.',
                  ),
                  'Secure connection failed' => t(
                    'নিরাপদ সংযোগ ব্যর্থ হয়েছে।',
                    'Secure connection failed.',
                  ),
                  'File must be at most 8 MB' => t(
                    'ফাইল সর্বোচ্চ ৮ MB হতে হবে।',
                    'File must be at most 8 MB.',
                  ),
                  'Unsupported file type' => t(
                    'ফাইলের ধরন সমর্থিত নয়।',
                    'Unsupported file type.',
                  ),
                  _ => e.message,
                }
              : t(
                  'কাজটি সম্পন্ন হয়নি। আবার চেষ্টা করুন।',
                  'Something went wrong. Please retry.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void go(String p) {
    setState(() {
      page = p;
      error = null;
    });
    // The role step shows each role's paper list, which only the documents payload carries. It is a caption, so a
    // failure leaves the step usable without it.
    if (p == 'role') unawaited(_loadChecklists());
  }

  Future<void> _loadChecklists() async {
    if (documents.isNotEmpty) return;
    try {
      final d = await api.request('GET', '/api/mobile/partner/documents');
      if (!mounted) return;
      setState(() {
        documents = (d['roles'] as List? ?? [])
            .whereType<Map>()
            .map(Json.from)
            .toList();
      });
    } catch (_) {
      // No list, no requirement card; the role choice still works.
    }
  }

  Future<void> authenticate(Json fields) => run(() async {
    final Json s;
    try {
      s = await api.auth(page == 'register' ? 'register' : 'login', fields);
    } on OtpRequired catch (otp) {
      if (!mounted) return;
      final data = otp.data;
      final challenge = '${data['challengeId']}';
      var first = true;
      final done = await askOtp<Json>(
        context,
        title: t('মোবাইল যাচাই', 'Verify your phone'),
        english: english,
        send: () async {
          if (first) {
            first = false; // the server sent the first code with the sign-in
            return data;
          }
          return api.request('POST', '/api/mobile/partner/login/resend', body: {'challengeId': challenge});
        },
        verify: (code) => api.authVerify(challenge, code),
      );
      if (done == null) return;
      return _signedIn(await api.finishAuth(done));
    }
    return _signedIn(s);
  });

  void _signedIn(Json s) {
    if (!mounted) return;
    setState(() {
      summary = s;
      page = page == 'login' ? 'dashboard' : 'status';
    });
  }

  Future<void> apply(Json fields) => run(() async {
    final s = await api.request(
      'POST',
      '/api/mobile/partner/apply',
      body: fields,
    );
    if (!mounted) return;
    setState(() {
      summary = s;
      page = 'status';
      documents = [];
    });
  });

  String? get primaryRole {
    final profiles = (summary['profiles'] as List? ?? []).whereType<Map>();
    return summary['primaryRole'] as String? ??
        (profiles.isEmpty ? null : profiles.first['role'] as String?);
  }

  Future<void> openWorkspace(String primary, [String section = 'setup']) async {
    final fromDashboard = page == 'dashboard';
    final documentsRequested = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => PartnerWorkspace(
          api: api,
          english: english,
          role: primary,
          section: section,
          openDocuments: () {
            Navigator.of(context).pop(true);
          },
        ),
      ),
    );
    if (!mounted) return;
    if (documentsRequested == true) {
      role = primary;
      docsFromDashboard = fromDashboard;
      selectedDocument = null;
      await run(loadDocs);
    } else {
      await refresh(dashboard: fromDashboard);
    }
  }

  Future<void> loadDocs() async {
    final d = await api.request('GET', '/api/mobile/partner/documents');
    if (!mounted) return;
    setState(() {
      documents = (d['roles'] as List? ?? [])
          .whereType<Map>()
          .map(Json.from)
          .toList();
      page = 'docs';
    });
  }

  void openDocumentCenter([String? type]) {
    final primary = primaryRole;
    if (primary == null) {
      go('status');
      return;
    }
    role = primary;
    docsFromDashboard = true;
    documentReturnPage = page == 'settings' ? 'settings' : 'dashboard';
    resumePreparation = type != null;
    selectedDocument = type;
    run(loadDocs);
  }

  void backFromSettingsOrDocuments() {
    if (page == 'docs' && selectedDocument != null) {
      setState(() => selectedDocument = null);
    } else if (page == 'docs' && docsFromDashboard) {
      docsFromDashboard = false;
      go(documentReturnPage);
    } else {
      go('dashboard');
    }
  }

  Future<void> _forgotPassword() async {
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TechnicianTheme(
          english: english,
          child: PasswordResetPage(api: api, english: english),
        ),
      ),
    );
    if (done != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          t(
            'নতুন পাসওয়ার্ড সেট হয়েছে। এখন লগইন করুন।',
            'Your new password is set. Please sign in.',
          ),
        ),
      ),
    );
  }

  Future<void> confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('লগআউট করবেন?', 'Sign out?')),
        content: Text(
          t(
            'এতে আপনার সব মোবাইল সেশন বন্ধ হবে।',
            'This ends all of your mobile sessions.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('লগআউট', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await signOut();
  }

  Future<void> upload(String type) => run(() async {
    final cameraOnly = ['NID_FRONT', 'NID_BACK', 'SELFIE'].contains(type);
    PlatformFile? file;
    if (cameraOnly) {
      file = await captureIdentity(type);
    } else {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'webp', 'pdf'],
        withData: true,
      );
      file = picked?.files.single;
    }
    if (file == null) return;
    if (mounted &&
        file.bytes != null &&
        !file.name.toLowerCase().endsWith('.pdf')) {
      file = await reviewPhoto(
        context,
        file.bytes!,
        aspectRatio: type == 'SELFIE' ? 1 : 1.586,
        english: english,
      );
      if (file == null) return;
      if (type == 'SELFIE' && file.bytes != null) {
        await validateSelfieCrop(file.bytes!, english: english);
      }
    }
    await api.request(
      'POST',
      '/api/mobile/partner/documents',
      file: file,
      role: role,
      type: type,
    );
    await loadDocs();
  });

  Future<void> refresh({bool dashboard = false}) => run(() async {
    final s = await api.request('GET', '/api/mobile/partner/me');
    if (mounted) {
      setState(() {
        summary = s;
        page = dashboard || (page == 'docs' && docsFromDashboard)
            ? 'dashboard'
            : 'status';
        docsFromDashboard = false;
      });
    }
  });

  Future<void> signOut() => run(() async {
    // Signing out needs the code sent to the partner's phone, so nobody else holding the phone can end the session.
    final grant = await askOtp<String>(
      context,
      title: t('লগআউটের জন্য যাচাই', 'Verify to sign out'),
      english: english,
      send: () => api.request('POST', '/api/mobile/partner/otp/request', body: {'purpose': 'LOGOUT'}),
      verify: (code) async => '${(await api.request('POST', '/api/mobile/partner/otp/verify', body: {'purpose': 'LOGOUT', 'code': code}))['grant']}',
    );
    if (grant == null) return;
    try {
      await TelemedPush.unregister(api.telemedRequest);
    } catch (_) {
      // Push cleanup is best effort.
    }
    await api.request('POST', '/api/mobile/partner/logout', body: {'otpToken': grant});
    await api.clearSession();
    if (mounted) {
      setState(() {
        summary = {};
        documents = [];
        page = 'login';
        error = null;
      });
    }
  });

  @override
  Widget build(BuildContext context) {
    if (page == 'dashboard') {
      return PartnerDashboard(
        api: api,
        summary: summary,
        english: english,
        openSection: (section) async {
          final primary = primaryRole;
          if (primary == null) {
            go('status');
            return;
          }
          await openWorkspace(primary, section);
        },
        openDocuments: openDocumentCenter,
        openAccount: () => go('settings'),
        signOut: confirmSignOut,
        changeLanguage: () => setState(() => english = !english),
        resumePreparation: resumePreparation,
        onPreparationResumed: () => resumePreparation = false,
      );
    }
    // Sign-in, sign-up and the role choice are shared and drawn in the partner teal. After that a technician keeps it,
    // while a doctor or a health worker continues on the app theme their own screens use.
    final shared = page == 'login' || page == 'register' || page == 'role';
    if (shared ||
        primaryRole == 'AI_TECHNICIAN' ||
        (page == 'form' && role == 'AI_TECHNICIAN')) {
      return TechnicianTheme(english: english, child: _page(context));
    }
    return _page(context);
  }

  Widget _page(BuildContext context) {
    final theme = Theme.of(context);
    final isAuth = page == 'login' || page == 'register';
    final profiles = (summary['profiles'] as List? ?? [])
        .whereType<Map>()
        .map(Json.from)
        .toList();
    final currentDocs = documents.where((d) => d['role'] == role).firstOrNull;
    return PopScope(
      canPop: page == 'login' || page == 'status',
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || busy) return;
        if (page == 'register') go('login');
        if (page == 'settings' ||
            (page == 'docs' &&
                (docsFromDashboard || selectedDocument != null))) {
          backFromSettingsOrDocuments();
        } else if (page == 'role' || page == 'form' || page == 'docs') {
          go('status');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: page == 'settings' || page == 'docs'
              ? BackButton(
                  onPressed: busy
                      ? null
                      : () {
                          if (page == 'docs' &&
                              !docsFromDashboard &&
                              selectedDocument == null) {
                            go('status');
                          } else {
                            backFromSettingsOrDocuments();
                          }
                        },
                )
              : page == 'register' || page == 'role' || page == 'form'
              ? BackButton(
                  onPressed: busy
                      ? null
                      : () => go(page == 'register' ? 'login' : 'status'),
                )
              : null,
          title: page == 'status'
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(t('আবেদনের অবস্থা', 'Application status')),
                    if (primaryRole != null)
                      Text(
                        roleName(primaryRole!),
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                )
              : Text(
                  page == 'settings'
                      ? t('সেটিংস', 'Settings')
                      // Short enough for a 320dp app bar next to the back
                      // button and the language action.
                      : page == 'docs'
                      ? t('ডকুমেন্ট', 'Documents')
                      : page == 'role'
                      ? t('কোন কাজে যোগ দেবেন?', 'Which work will you join?')
                      : page == 'form'
                      ? role == 'AI_TECHNICIAN'
                            ? t('প্রজনন কর্মীর আবেদন', 'Breeding technician application')
                            : t('পেশাগত আবেদন', 'Professional application')
                      : t('পার্টনার', 'Partner'),
                ),
          actions: [
            TextButton(
              onPressed: busy ? null : () => setState(() => english = !english),
              child: Text(english ? 'বাংলা' : 'English'),
            ),
          ],
        ),
        body: SafeArea(
          child: page == 'loading'
              ? const Center(child: CircularProgressIndicator())
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (isAuth) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: AspectRatio(
                                aspectRatio: 7 / 3,
                                child: Image.asset(
                                  'assets/brand/illustrations/ai_technician_cattle_service.png',
                                  fit: BoxFit.cover,
                                  cacheWidth: 1200,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                          ],
                          if (error != null) ...[
                            Semantics(
                              liveRegion: true,
                              child: Card(
                                color: theme.colorScheme.errorContainer,
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(
                                    error!,
                                    style: TextStyle(
                                      color: theme.colorScheme.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (isAuth && !api.configured) ...[
                            Text(
                              t(
                                'সার্ভারের ঠিকানা পাওয়া যায়নি। নেটওয়ার্ক ও API কনফিগারেশন দেখুন।',
                                'Server address unavailable. Check network and API configuration.',
                              ),
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 16),
                          ],
                          if (isAuth) ...[
                            if (page == 'login' && restoreFailed) ...[
                              OutlinedButton.icon(
                                onPressed: busy ? null : retryRestore,
                                icon: const Icon(Icons.refresh),
                                label: Text(
                                  t(
                                    'সেশন আবার যাচাই করুন',
                                    'Retry session verification',
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            _Heading(
                              page == 'login'
                                  ? t('প্রাণী ডাক্তার পার্টনার', 'Prani Doctor Partner')
                                  : t('অ্যাকাউন্ট খুলুন', 'Create an account'),
                              page == 'login'
                                  ? t(
                                      'ডাক্তার, প্রজনন কর্মী ও স্বাস্থ্যকর্মীর কাজের অ্যাপ',
                                      'The work app for doctors, breeding technicians and health workers',
                                    )
                                  : t(
                                      'আগে অ্যাকাউন্ট খুলুন। কোন কাজ করবেন তা পরের ধাপে বাছবেন।',
                                      'Create your account first. You choose your role in the next step.',
                                    ),
                            ),
                            _AuthForm(
                              key: ValueKey(page),
                              register: page == 'register',
                              t: t,
                              busy: busy,
                              enabled: api.configured,
                              submit: authenticate,
                            ),
                            if (page == 'login')
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: busy || !api.configured
                                      ? null
                                      : _forgotPassword,
                                  child: Text(
                                    t('পাসওয়ার্ড ভুলে গেছেন?', 'Forgot password?'),
                                  ),
                                ),
                              ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => go(
                                      page == 'login' ? 'register' : 'login',
                                    ),
                              child: Text(
                                page == 'login'
                                    ? t('নতুন অ্যাকাউন্ট খুলুন', 'Create a new account')
                                    : t('লগইনে ফিরে যান', 'Back to sign in'),
                              ),
                            ),
                          ],
                          if (page == 'status') ...[
                            if (profiles.isEmpty)
                              _Heading(
                                t('পার্টনার প্রোফাইল', 'Partner profile'),
                                (summary['user'] as Map?)?['name'] as String? ??
                                    '',
                              ),
                            OutlinedButton.icon(
                              onPressed: busy ? null : () => go('dashboard'),
                              icon: const Icon(Icons.dashboard_outlined),
                              label: Text(
                                t('ড্যাশবোর্ডে যান', 'Open dashboard'),
                              ),
                            ),
                            if (profiles.isEmpty)
                              Text(
                                t(
                                  'এখনও কোনো পেশাগত আবেদন করা হয়নি।',
                                  'No professional application yet.',
                                ),
                              ),
                            for (final p in profiles)
                              _applicationCard(theme, p),
                            const SizedBox(height: 16),
                            if (profiles.isNotEmpty)
                              FilledButton.icon(
                                onPressed: busy
                                    ? null
                                    : () => openWorkspace(
                                        summary['primaryRole'] as String? ??
                                            profiles.first['role'] as String,
                                      ),
                                icon: const Icon(
                                  Icons.dashboard_customize_outlined,
                                ),
                                label: Text(
                                  t(
                                    'প্রোফাইল ও সেবা সেটআপ',
                                    'Set up profile and services',
                                  ),
                                ),
                              ),
                            TextButton(
                              onPressed: busy ? null : () => go('role'),
                              child: Text(
                                t('পেশাগত আবেদন', 'Apply for a role'),
                              ),
                            ),
                            TextButton(
                              onPressed: busy ? null : refresh,
                              child: Text(
                                t('স্ট্যাটাস হালনাগাদ', 'Refresh status'),
                              ),
                            ),
                            TextButton(
                              onPressed: busy ? null : confirmSignOut,
                              child: Text(t('লগআউট', 'Sign out')),
                            ),
                          ],
                          if (page == 'role') ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: AspectRatio(
                                aspectRatio: 7 / 3,
                                child: Image.asset(
                                  'assets/brand/illustrations/ai_technician_cattle_service.png',
                                  fit: BoxFit.cover,
                                  cacheWidth: 1200,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            for (final r in [
                              'DOCTOR',
                              'AI_TECHNICIAN',
                              'HEALTH_WORKER',
                            ])
                              Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _RoleOption(
                                  title: roleName(r),
                                  caption: switch (r) {
                                    'DOCTOR' => t(
                                      'চিকিৎসা, পরামর্শ ও প্রেসক্রিপশন',
                                      'Treatment, advice and prescriptions',
                                    ),
                                    'AI_TECHNICIAN' => t(
                                      'কৃত্রিম প্রজনন, সিমেন স্টক ও ফলোআপ',
                                      'Artificial insemination, semen stock and follow-up',
                                    ),
                                    _ => t(
                                      'ইনজেকশন, স্যালাইন ও ডাক্তারের নির্দেশে সেবা',
                                      'Injections, saline and care under a doctor',
                                    ),
                                  },
                                  selected: role == r,
                                  onTap: busy ? null : () => setState(() => role = r),
                                ),
                              ),
                            _roleRequirements(theme),
                            const SizedBox(height: 20),
                            FilledButton(
                              onPressed: busy ? null : () => go('form'),
                              child: Text(
                                t(
                                  '${roleName(role)} হিসেবে আবেদন',
                                  'Apply as ${roleName(role)}',
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => go('status'),
                              child: Text(t('ফিরে যান', 'Back')),
                            ),
                          ],
                          if (page == 'form') ...[
                            _StepHeader(
                              step: 1,
                              label: t(
                                'ধাপ ১/৩: পেশার তথ্য',
                                'Step 1 of 3: professional details',
                              ),
                            ),
                            _RoleForm(
                              key: ValueKey(role),
                              role: role,
                              t: t,
                              busy: busy,
                              submit: apply,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              t(
                                'ফোন নম্বর বা অন্য যোগাযোগের তথ্য লিখবেন না',
                                'Do not write phone numbers or other contact details',
                              ),
                              style: theme.textTheme.bodySmall,
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: busy ? null : () => go('role'),
                              child: Text(
                                t('পূর্বের ধাপ: পেশা', 'Previous step: role'),
                              ),
                            ),
                          ],
                          if (page == 'settings')
                            PartnerAccountSettings(
                              english: english,
                              dashboard: () => go('dashboard'),
                              profile: () {
                                final primary = primaryRole;
                                go('dashboard');
                                if (primary != null) {
                                  openWorkspace(primary, 'profile');
                                }
                              },
                              documents: openDocumentCenter,
                              language: () =>
                                  setState(() => english = !english),
                              signOut: confirmSignOut,
                            ),
                          if (page == 'docs') ...[
                            if (currentDocs != null) ...[
                              _StepHeader(
                                step: 2,
                                label: t(
                                  'ধাপ ২/৩: ডকুমেন্ট',
                                  'Step 2 of 3: documents',
                                ),
                              ),
                              _documentsSummary(theme, currentDocs),
                              const SizedBox(height: 12),
                              PartnerDocumentSections(
                                api: api,
                                documents:
                                    (currentDocs['documents'] as List? ?? [])
                                        .whereType<Map>()
                                        .toList(),
                                english: english,
                                checklist:
                                    (currentDocs['checklist'] as List? ?? [])
                                        .whereType<Map>()
                                        .toList(),
                                selected: selectedDocument,
                                busy: busy,
                                select: (type) =>
                                    setState(() => selectedDocument = type),
                                upload: upload,
                              ),
                            ] else ...[
                              Text(
                                t(
                                  'নথির তালিকা পাওয়া যায়নি।',
                                  'Document checklist unavailable.',
                                ),
                              ),
                              TextButton(
                                onPressed: busy ? null : () => run(loadDocs),
                                child: Text(t('আবার চেষ্টা করুন', 'Retry')),
                              ),
                            ],
                            if (error != null)
                              Text(
                                error!,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                ),
                              ),
                            if (selectedDocument != null)
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => setState(
                                        () => selectedDocument = null,
                                      ),
                                child: Text(
                                  t('নথির তালিকায় ফিরুন', 'Back to documents'),
                                ),
                              ),
                          ],
                          if (busy) ...[
                            const SizedBox(height: 16),
                            const LinearProgressIndicator(),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  String? _shortDate(Object? raw) {
    final at = raw is String ? DateTime.tryParse(raw) : null;
    if (at == null) return null;
    final local = at.toUtc().add(const Duration(hours: 6));
    const months = [
      'জানুয়ারি',
      'ফেব্রুয়ারি',
      'মার্চ',
      'এপ্রিল',
      'মে',
      'জুন',
      'জুলাই',
      'আগস্ট',
      'সেপ্টেম্বর',
      'অক্টোবর',
      'নভেম্বর',
      'ডিসেম্বর',
    ];
    const monthsEn = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return english
        ? '${local.day} ${monthsEn[local.month - 1]}'
        : '${bnDigits('${local.day}', false)} '
              '${months[local.month - 1]}';
  }

  /// One application, as a state card plus the progress it has made. The card is the same shape for every status —
  /// submitted, under review, correction, rejected, approved, suspended — so an applicant never has to work out which
  /// layout they are looking at.
  Widget _applicationCard(ThemeData theme, Json p) {
    final roleKey = p['role'] as String;
    final providerStatus = p['providerStatus'] as String?;
    final correction =
        p['needsCorrection'] == true || providerStatus == 'REJECTED';
    final note = p['reviewNote'] is String ? p['reviewNote'] as String : null;
    final approved = providerStatus == 'ACTIVE';
    final warning = theme.colorScheme.error;
    final box = BoxDecoration(
      color: _cardColor(theme),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: theme.dividerColor),
    );
    final reviewedAt = _shortDate(p['reviewedAt']);
    final steps = <({String label, bool done, bool current, String? date})>[
      (
        label: t('আবেদন জমা', 'Application submitted'),
        done: true,
        current: false,
        date: null,
      ),
      (
        label: t('যাচাই শুরু', 'Review started'),
        done: approved || correction,
        current: !approved && !correction,
        date: reviewedAt,
      ),
      if (correction)
        (
          label: t('সংশোধন', 'Correction'),
          done: false,
          current: true,
          date: null,
        ),
      (
        label: t('অনুমোদন', 'Approval'),
        done: approved,
        current: false,
        date: approved ? reviewedAt : null,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: box,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: (correction ? warning : theme.colorScheme.primary)
                            .withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        correction
                            ? Icons.priority_high
                            : approved
                            ? Icons.check
                            : Icons.schedule,
                        size: 20,
                        color: correction
                            ? warning
                            : theme.colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            correction
                                ? t('সংশোধন দরকার', 'Changes needed')
                                : _status(providerStatus, false),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            roleName(roleKey),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (correction && note != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: warning.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.priority_high, size: 18, color: warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(note, style: theme.textTheme.bodyMedium),
                        ),
                      ],
                    ),
                  ),
                ],
                if (correction) ...[
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () {
                            role = roleKey;
                            selectedDocument = null;
                            run(loadDocs);
                          },
                    child: Text(
                      t('সনদের ছবি আবার দিন', 'Upload the papers again'),
                    ),
                  ),
                  TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            role = roleKey;
                            go('form');
                          },
                    child: Text(
                      t('আবেদন সংশোধন', 'Correct the application'),
                    ),
                  ),
                ] else if (providerStatus == 'PENDING_VERIFICATION')
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: busy
                          ? null
                          : () {
                              role = roleKey;
                              selectedDocument = null;
                              run(loadDocs);
                            },
                      child: Text(
                        t('ডকুমেন্ট দেখুন', 'View documents'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            decoration: box,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  t('আবেদনের অগ্রগতি', 'Application progress'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < steps.length; i++)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Column(
                          children: [
                            _stepMark(
                              theme,
                              done: steps[i].done,
                              current: steps[i].current,
                            ),
                            if (i < steps.length - 1)
                              Expanded(
                                child: Container(
                                  width: 2,
                                  color: steps[i + 1].done ||
                                          steps[i + 1].current
                                      ? theme.colorScheme.primary
                                      : theme.dividerColor,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  steps[i].label,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight:
                                        steps[i].done || steps[i].current
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: steps[i].done || steps[i].current
                                        ? theme.colorScheme.onSurface
                                        : theme.hintColor,
                                  ),
                                ),
                                if (steps[i].date != null)
                                  Text(
                                    steps[i].date!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.hintColor,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _stepMark(
    ThemeData theme, {
    required bool done,
    required bool current,
  }) {
    return Container(
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? theme.colorScheme.primary
            : current
            ? theme.colorScheme.primary.withValues(alpha: 0.14)
            : Colors.transparent,
        border: Border.all(
          color: done || current
              ? theme.colorScheme.primary
              : theme.dividerColor,
          width: 2,
        ),
      ),
      child: done
          ? Icon(
              Icons.check,
              size: 12,
              color: theme.colorScheme.onPrimary,
            )
          : current
          ? Center(
              child: Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: theme.colorScheme.primary,
                ),
              ),
            )
          : null,
    );
  }

  /// How many of the papers this role needs are already accepted. Both numbers come from the checklist; nothing is
  /// said when the checklist is empty.
  Widget _documentsSummary(ThemeData theme, Json roleEntry) {
    final checklist = (roleEntry['checklist'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final required = checklist.where((c) => c['required'] == true).toList();
    if (required.isEmpty) return const SizedBox.shrink();
    final done = required.where((c) => c['state'] == 'APPROVED').length;
    return Text(
      t(
        '${bnDigits('${required.length}', english)}টির মধ্যে '
            '${bnDigits('$done', english)}টি আবশ্যক কাগজ দেওয়া হয়েছে',
        '${bnDigits('$done', english)} of '
            '${bnDigits('${required.length}', english)} required papers submitted',
      ),
      style: theme.textTheme.bodyMedium,
    );
  }

  /// The paper list for the role picked above, straight from the server checklist. Nothing is drawn when the list is
  /// unavailable: an invented requirement would send an applicant after a paper nobody asked for.
  Widget _roleRequirements(ThemeData theme) {
    final entry = documents.where((d) => d['role'] == role).firstOrNull;
    final checklist = (entry?['checklist'] as List? ?? [])
        .whereType<Map>()
        .toList();
    if (checklist.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(
        color: _cardColor(theme),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('যা লাগবে', 'What you need'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < checklist.length; i++) ...[
            if (i > 0) Divider(height: 1, color: theme.dividerColor),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      partnerDocumentName(
                        checklist[i]['type'] as String,
                        english,
                        checklist[i]['labelBn'] as String?,
                      ),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    checklist[i]['required'] == true
                        ? t('আবশ্যক', 'Required')
                        : t('ঐচ্ছিক', 'Optional'),
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: checklist[i]['required'] == true
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _status(String? s, bool correction) {
    if (correction) return t('সংশোধন প্রয়োজন', 'Changes requested');
    return switch (s) {
      'ACTIVE' => t('অনুমোদিত', 'Approved'),
      'REJECTED' => t('প্রত্যাখ্যাত', 'Rejected'),
      'SUSPENDED' => t('স্থগিত', 'Suspended'),
      _ => t('যাচাই অপেক্ষমান', 'Pending verification'),
    };
  }
}

/// White on the technician theme, whose `surface` is the grey page; the app theme's own surface everywhere else.
Color _cardColor(ThemeData theme) =>
    theme.extension<TechnicianColors>()?.cardSurface ?? theme.colorScheme.surface;

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.subtitle);
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.5),
        ),
      ],
    ),
  );
}

class _ProgressLabel extends StatelessWidget {
  const _ProgressLabel(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

/// The three-segment bar and its label above an application page. The filled segments are the steps already passed,
/// so the applicant can see how far along they are without counting headings.
class _StepHeader extends StatelessWidget {
  const _StepHeader({required this.step, required this.label});

  final int step;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < 3; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 4,
                    decoration: BoxDecoration(
                      color: i < step
                          ? theme.colorScheme.primary
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          _ProgressLabel(label),
        ],
      ),
    );
  }
}

/// One role in the choose-role list: a radio mark, the role's name and one line about the work.
class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.title,
    required this.caption,
    required this.selected,
    this.onTap,
  });

  final String title;
  final String caption;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final marked = selected ? theme.colorScheme.primary : theme.hintColor;
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.06)
                : _cardColor(theme),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? theme.colorScheme.primary : theme.dividerColor,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: marked, width: 2),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(caption, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef Translate = String Function(String, String);
typedef Submit = Future<void> Function(Json);

/// Bengali digits in Bengali mode. The onboarding screens count papers and steps, and a Latin digit beside Bengali
/// text reads as a different number to a technician who only reads Bengali.
String bnDigits(String value, bool english) => english
    ? value
    : value.replaceAllMapped(
        RegExp('[0-9]'),
        (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)],
      );

class _AuthForm extends StatefulWidget {
  const _AuthForm({
    super.key,
    required this.register,
    required this.t,
    required this.busy,
    required this.enabled,
    required this.submit,
  });
  final bool register, busy, enabled;
  final Translate t;
  final Submit submit;
  @override
  State<_AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<_AuthForm> {
  final key = GlobalKey<FormState>();
  final values = <String, String>{};
  bool hidden = true;
  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    // Label above the box and a bare hint inside it, as in the design: a floating label over a filled box reads as two
    // labels on a narrow screen.
    Widget field(
      String id,
      String label,
      String hint, {
      bool password = false,
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            obscureText: password && hidden,
            keyboardType: keyboard,
            autocorrect: !password,
            enableSuggestions: !password,
            decoration: InputDecoration(
              hintText: hint,
              suffixIcon: password
                  ? IconButton(
                      tooltip: t(
                        'পাসওয়ার্ড দেখান বা লুকান',
                        'Toggle password visibility',
                      ),
                      onPressed: () => setState(() => hidden = !hidden),
                      icon: Icon(
                        hidden
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    )
                  : null,
            ),
            onChanged: (v) => values[id] = v,
            validator: (v) {
              if (v == null || v.trim().isEmpty) {
                return t('এই তথ্য প্রয়োজন', 'Required');
              }
              if (id == 'email' &&
                  !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v.trim())) {
                return t('সঠিক ইমেইল দিন', 'Enter a valid email');
              }
              if (id == 'password' &&
                  widget.register &&
                  (v.length < 8 ||
                      !RegExp('[A-Za-zঀ-৿]').hasMatch(v) ||
                      !RegExp('[0-9]').hasMatch(v))) {
                return t(
                  'কমপক্ষে ৮ অক্ষর, বর্ণ ও সংখ্যা দিন',
                  'Use at least 8 characters with letters and numbers',
                );
              }
              return null;
            },
          ),
        ],
      ),
    );
    return Form(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.register) ...[
            field(
              'name',
              t('পূর্ণ নাম', 'Full name'),
              t('জাতীয় পরিচয়পত্রের মতো', 'As on your identity document'),
            ),
            field(
              'mobile',
              t('ফোন নম্বর', 'Phone number'),
              '01XXXXXXXXX',
              keyboard: TextInputType.phone,
            ),
            field(
              'email',
              t('ইমেইল', 'Email'),
              'name@example.com',
              keyboard: TextInputType.emailAddress,
            ),
          ] else
            field(
              'identifier',
              t('ফোন নম্বর বা ইমেইল', 'Phone number or email'),
              '01XXXXXXXXX',
            ),
          field(
            'password',
            t('পাসওয়ার্ড', 'Password'),
            t('পাসওয়ার্ড লিখুন', 'Enter your password'),
            password: true,
          ),
          FilledButton(
            onPressed: widget.busy || !widget.enabled
                ? null
                : () {
                    if (key.currentState!.validate()) {
                      widget.submit({
                        for (final entry in values.entries)
                          entry.key: entry.key == 'password'
                              ? entry.value
                              : entry.value.trim(),
                      });
                    }
                  },
            child: Text(
              widget.register
                  ? t('অ্যাকাউন্ট খুলুন', 'Create account')
                  : t('লগইন করুন', 'Sign in'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleForm extends StatefulWidget {
  const _RoleForm({
    super.key,
    required this.role,
    required this.t,
    required this.busy,
    required this.submit,
  });
  final String role;
  final Translate t;
  final bool busy;
  final Submit submit;
  @override
  State<_RoleForm> createState() => _RoleFormState();
}

class _RoleFormState extends State<_RoleForm> {
  final key = GlobalKey<FormState>();
  final values = <String, String>{};
  final species = <String>{};
  bool speciesError = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    Widget field(
      String id,
      String label, {
      bool optional = false,
      bool number = false,
      String? hint,
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            keyboardType: number ? TextInputType.number : TextInputType.text,
            minLines: lines,
            maxLines: lines,
            decoration: InputDecoration(hintText: hint),
            onChanged: (v) => values[id] = v.trim(),
            validator: (v) {
              final text = v?.trim() ?? '';
              if (!optional && text.length < (id == 'licenseNumber' ? 3 : 2)) {
                return t('সঠিক তথ্য দিন', 'Enter valid information');
              }
              if (number &&
                  text.isNotEmpty &&
                  (int.tryParse(text) == null ||
                      int.parse(text) < 0 ||
                      int.parse(text) > 70)) {
                return t('০ থেকে ৭০ দিন', 'Enter a number from 0 to 70');
              }
              return null;
            },
          ),
        ],
      ),
    );
    return Form(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.role == 'DOCTOR') ...[
            field(
              'licenseNumber',
              t('বিভিসি রেজিস্ট্রেশন নম্বর', 'BVC registration number'),
            ),
            field('degree', t('ডিগ্রি', 'Degree')),
            field(
              'specialization',
              t('বিশেষায়ন (ঐচ্ছিক)', 'Specialization (optional)'),
              optional: true,
            ),
            Text(
              t('প্রাণীর ধরন নির্বাচন করুন', 'Select animal categories'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final entry in {
              'cattle_goat': t('গরু ও ছাগল', 'Cattle and goats'),
              'poultry_duck': t('হাঁস ও মুরগি', 'Poultry and ducks'),
            }.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(entry.value),
                value: species.contains(entry.key),
                onChanged: (v) => setState(() {
                  if (v == true) {
                    species.add(entry.key);
                  } else {
                    species.remove(entry.key);
                  }
                  speciesError = false;
                }),
              ),
            if (speciesError)
              Text(
                t(
                  'অন্তত একটি ধরন নির্বাচন করুন',
                  'Select at least one category',
                ),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 16),
          ],
          if (widget.role == 'AI_TECHNICIAN') ...[
            field(
              'trainingProvider',
              t('প্রশিক্ষণ প্রতিষ্ঠান', 'Training provider'),
              hint: t('প্রতিষ্ঠানের নাম', 'Name of the institution'),
            ),
            field(
              'certificateNumber',
              t('সনদ নম্বর', 'Certificate number'),
              hint: t('সনদে যেমন লেখা আছে', 'As written on the certificate'),
            ),
          ],
          if (widget.role == 'HEALTH_WORKER')
            field(
              'certification',
              t('প্রশিক্ষণ বা সনদের বিবরণ', 'Certification'),
            ),
          field(
            'experienceYears',
            t('অভিজ্ঞতা, বছর (ঐচ্ছিক)', 'Years of experience (optional)'),
            optional: true,
            number: true,
          ),
          field(
            'bio',
            t('সংক্ষিপ্ত পরিচিতি (ঐচ্ছিক)', 'Short bio (optional)'),
            optional: true,
            lines: 3,
            hint: t(
              'কোন এলাকায়, কী ধরনের খামারে কাজ করেছেন',
              'Where and on what kind of farm you have worked',
            ),
          ),
          FilledButton(
            onPressed: widget.busy
                ? null
                : () {
                    final valid = key.currentState!.validate();
                    if (widget.role == 'DOCTOR' && species.isEmpty) {
                      setState(() => speciesError = true);
                    }
                    if (!valid ||
                        (widget.role == 'DOCTOR' && species.isEmpty)) {
                      return;
                    }
                    final body = <String, dynamic>{'role': widget.role};
                    for (final entry in values.entries) {
                      if (entry.value.isNotEmpty) {
                        body[entry.key] = entry.key == 'experienceYears'
                            ? int.parse(entry.value)
                            : entry.value;
                      }
                    }
                    if (widget.role == 'DOCTOR') {
                      body['speciesFocus'] = species.toList();
                    }
                    widget.submit(body);
                  },
            child: Text(
              t(
                'আবেদন পাঠিয়ে ডকুমেন্ট দিন',
                'Submit application and add documents',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
