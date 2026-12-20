import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart';

import '../../core/network/partner_api.dart';
import 'identity_capture.dart';
import 'partner_workspace.dart';
import 'photo_review.dart';
import 'partner_document_sections.dart';
import '../home/partner_dashboard.dart';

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
    'DOCTOR' => t('পশুচিকিৎসক', 'Veterinarian'),
    'AI_TECHNICIAN' => t('এআই টেকনিশিয়ান', 'AI Technician'),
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

  void go(String p) => setState(() {
    page = p;
    error = null;
  });

  Future<void> authenticate(Json fields) => run(() async {
    final s = await api.auth(page == 'register' ? 'register' : 'login', fields);
    if (!mounted) return;
    setState(() {
      summary = s;
      page = page == 'login' ? 'dashboard' : 'status';
    });
  });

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
    // Local credentials are always removed, even when the server is unavailable.
    try {
      await TelemedPush.unregister(api.telemedRequest);
      await api.request('POST', '/api/mobile/auth/logout');
    } finally {
      await api.clearSession();
      if (mounted) {
        setState(() {
          summary = {};
          documents = [];
          page = 'login';
          error = null;
        });
      }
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
              : null,
          title: Text(
            page == 'settings'
                ? t('সেটিংস', 'Settings')
                : page == 'docs'
                ? t('পরিচয় ও সনদ', 'Identity and credentials')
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
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: theme.brightness == Brightness.dark
                                      ? ThemeData.light().colorScheme.surface
                                      : theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Image.asset(
                                  'assets/brand/logos/app_header_logo.png',
                                  height: 56,
                                  cacheWidth: 640,
                                  fit: BoxFit.contain,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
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
                                  ? t('পার্টনার লগইন', 'Partner sign in')
                                  : t('অ্যাকাউন্ট তৈরি', 'Create an account'),
                              page == 'login'
                                  ? t(
                                      'আপনার ইমেইল বা মোবাইল নম্বর দিয়ে প্রবেশ করুন।',
                                      'Sign in with your email or mobile number.',
                                    )
                                  : t(
                                      'প্রথমে আপনার ব্যক্তিগত অ্যাকাউন্ট তৈরি করুন।',
                                      'Create your personal account first.',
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
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => go(
                                      page == 'login' ? 'register' : 'login',
                                    ),
                              child: Text(
                                page == 'login'
                                    ? t(
                                        'নতুন অ্যাকাউন্ট তৈরি করুন',
                                        'Create an account',
                                      )
                                    : t('লগইনে ফিরে যান', 'Back to sign in'),
                              ),
                            ),
                          ],
                          if (page == 'status') ...[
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
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        roleName(p['role'] as String),
                                        style: theme.textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        _status(
                                          p['providerStatus'] as String?,
                                          p['needsCorrection'] == true,
                                        ),
                                      ),
                                      if (p['reviewNote'] is String)
                                        Text(p['reviewNote'] as String),
                                      if (p['providerStatus'] ==
                                              'PENDING_VERIFICATION' ||
                                          p['providerStatus'] ==
                                              'REJECTED') ...[
                                        TextButton(
                                          onPressed: busy
                                              ? null
                                              : () {
                                                  role = p['role'] as String;
                                                  selectedDocument = null;
                                                  run(loadDocs);
                                                },
                                          child: Text(
                                            t(
                                              'ডকুমেন্ট দেখুন',
                                              'View documents',
                                            ),
                                          ),
                                        ),
                                        if (p['needsCorrection'] == true ||
                                            p['providerStatus'] == 'REJECTED')
                                          TextButton(
                                            onPressed: busy
                                                ? null
                                                : () {
                                                    role = p['role'] as String;
                                                    go('form');
                                                  },
                                            child: Text(
                                              t(
                                                'আবেদন সংশোধন',
                                                'Correct application',
                                              ),
                                            ),
                                          ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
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
                            _ProgressLabel(t('ধাপ ১ / ৩', 'Step 1 of 3')),
                            _Heading(
                              t('পেশা নির্বাচন', 'Select a role'),
                              t(
                                'যে ভূমিকায় আবেদন করবেন সেটি বেছে নিন।',
                                'Choose the role you want to apply for.',
                              ),
                            ),
                            for (final r in [
                              'DOCTOR',
                              'AI_TECHNICIAN',
                              'HEALTH_WORKER',
                            ])
                              Card(
                                child: ListTile(
                                  leading: Icon(
                                    r == 'DOCTOR'
                                        ? Icons.medical_services_outlined
                                        : r == 'AI_TECHNICIAN'
                                        ? Icons.biotech_outlined
                                        : Icons.health_and_safety_outlined,
                                  ),
                                  title: Text(roleName(r)),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: busy
                                      ? null
                                      : () {
                                          role = r;
                                          go('form');
                                        },
                                ),
                              ),
                            TextButton(
                              onPressed: () => go('status'),
                              child: Text(t('ফিরে যান', 'Back')),
                            ),
                          ],
                          if (page == 'form') ...[
                            _ProgressLabel(t('ধাপ ২ / ৩', 'Step 2 of 3')),
                            _Heading(
                              roleName(role),
                              t(
                                'পেশাগত তথ্য পূরণ করে আবেদন পাঠান।',
                                'Enter your professional details to submit the application.',
                              ),
                            ),
                            _RoleForm(
                              key: ValueKey(role),
                              role: role,
                              t: t,
                              busy: busy,
                              submit: apply,
                            ),
                            TextButton(
                              onPressed: busy ? null : () => go('status'),
                              child: Text(t('ফিরে যান', 'Back')),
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
                            if (currentDocs != null)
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
                              )
                            else ...[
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

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.subtitle);
  final String title, subtitle;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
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

typedef Translate = String Function(String, String);
typedef Submit = Future<void> Function(Json);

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
    Widget field(
      String id,
      String label, {
      bool password = false,
      TextInputType? keyboard,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        obscureText: password && hidden,
        keyboardType: keyboard,
        autocorrect: !password,
        enableSuggestions: !password,
        decoration: InputDecoration(
          labelText: label,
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
    );
    return Form(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.register) ...[
            field('name', t('পূর্ণ নাম', 'Full name')),
            field(
              'mobile',
              t('মোবাইল নম্বর', 'Mobile number'),
              keyboard: TextInputType.phone,
            ),
            field(
              'email',
              t('ইমেইল', 'Email'),
              keyboard: TextInputType.emailAddress,
            ),
          ] else
            field('identifier', t('ইমেইল বা মোবাইল', 'Email or mobile')),
          field('password', t('পাসওয়ার্ড', 'Password'), password: true),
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
                  ? t('অ্যাকাউন্ট তৈরি করুন', 'Create account')
                  : t('লগইন', 'Sign in'),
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
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label),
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
            ),
            field('certificateNumber', t('সনদ নম্বর', 'Certificate number')),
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
