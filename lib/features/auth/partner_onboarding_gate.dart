import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

/// Compile-time switch (`--dart-define=DYNAMIC_ONBOARDING_ENABLED=true`). The
/// server has its own switch; both must be on before anyone sees this flow.
class PartnerDynamicOnboardingFlags {
  const PartnerDynamicOnboardingFlags._();
  static const enabled = bool.fromEnvironment('DYNAMIC_ONBOARDING_ENABLED');
}

const _partnerWorkflowKey = 'partner_context_v1';

/// Footer copy matches the step body, which renders the server's Bengali
/// labels. All new Bengali copy is flagged for native review.
const _skipBn = 'এড়িয়ে যান'; // needsReview
const _saveContinueBn = 'সংরক্ষণ করে চালিয়ে যান'; // needsReview

/// The mobile API answers `{ ok, data }`; the onboarding envelope is `{ data }`.
Map<String, dynamic> _unwrap(dynamic raw) {
  final map = raw is Map ? raw : const <String, dynamic>{};
  final data = map['data'];
  return Map<String, dynamic>.from(data is Map ? data : map);
}

/// Shows one optional `partner_context_v1` step before the existing partner
/// flow, and only when the compile-time flag is on. Anything that fails falls
/// straight through to the existing flow (fail open); the step is never
/// required and no second readiness checklist is added.
class PartnerOnboardingGate extends StatefulWidget {
  const PartnerOnboardingGate({
    super.key,
    this.api,
    required this.child,
    this.forceEnabled = false,
  });

  final PartnerApi? api;
  final Widget child;

  /// Test-only bypass for the compile-time flag so widget tests can exercise
  /// the step UI without a `--dart-define`. Production code never sets this.
  final bool forceEnabled;

  @override
  State<PartnerOnboardingGate> createState() => _PartnerOnboardingGateState();
}

class _PartnerOnboardingGateState extends State<PartnerOnboardingGate> {
  late final api = widget.api ?? PartnerApi();

  /// null = still deciding; 'flow' = show child; 'step' = show the step.
  String? phase;
  bool loading = true;
  bool failed = false;
  bool saving = false;
  String? error;
  List<Map<String, dynamic>> steps = const [];
  String? answer;

  @override
  void initState() {
    super.initState();
    final enabled = widget.forceEnabled || PartnerDynamicOnboardingFlags.enabled;
    if (!enabled) {
      phase = 'flow';
    } else {
      _check();
    }
  }

  Future<void> _check() async {
    try {
      final data = _unwrap(
        await api.partnerOnboarding('GET', '/$_partnerWorkflowKey'),
      );
      final progress = data['progress'];
      if (progress is Map && progress['status'] == 'COMPLETED') {
        setState(() { phase = 'flow'; loading = false; });
        return;
      }
      final definition = data['definition'];
      final defs =
          (definition is Map ? definition['steps'] as List? : null) ?? const [];
      final parsed =
          defs.whereType<Map>().map(Map<String, dynamic>.from).toList();
      setState(() {
        steps = parsed;
        loading = false;
        phase = parsed.isEmpty ? 'flow' : 'step';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        failed = true;
        phase = 'flow'; // fail open: never block the existing flow
      });
    }
  }

  void _skip() {
    setState(() => phase = 'flow');
  }

  Future<void> _saveAndContinue() async {
    if (answer == null) {
      _skip();
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await api.partnerOnboarding(
        'PUT',
        '/$_partnerWorkflowKey/answers/service_focus',
        body: {'value': answer},
      );
    } catch (_) {
      // The step is optional; a save failure must never block the app.
    }
    try {
      await api.partnerOnboarding('POST', '/$_partnerWorkflowKey/complete');
    } catch (_) {
      // Same policy: proceed regardless.
    }
    if (!mounted) return;
    setState(() {
      saving = false;
      phase = 'flow';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (phase == 'flow') return widget.child;
    if (phase == 'step') return _buildStep(context);
    return _buildLoading(context);
  }

  Widget _buildLoading(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Partner setup'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final step = steps.isEmpty ? null : steps.first;
    final optionLabels =
        (step?['optionLabels'] is Map
            ? step!['optionLabels'] as Map
            : const <String, dynamic>{});
    final options =
        (step?['options'] is List
            ? (step!['options'] as List).whereType<String>().toList()
            : const <String>[]);
    String label(Object? raw) {
      if (raw is! Map) return '';
      final text = raw['bn'] ?? raw['en'];
      return text is String ? text : '';
    }

    final title = label(step?['label']);
    final help = label(step?['help']);

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                child: Row(
                  children: [
                    Icon(Icons.emoji_objects_outlined, color: scheme.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (help.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(help, style: theme.textTheme.bodyMedium),
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final option in options)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _PartnerChoiceCard(
                          label: label(optionLabels[option]).isEmpty
                              ? option
                              : label(optionLabels[option]),
                          selected: answer == option,
                          enabled: !saving,
                          onTap: () => setState(() => answer = option),
                        ),
                      ),
                    if (error != null)
                      Semantics(
                        liveRegion: true,
                        child: Card(
                          color: scheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(error!, style: TextStyle(color: scheme.onErrorContainer)),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 360;
                      final skip = OutlinedButton(
                        onPressed: saving ? null : _skip,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 52),
                          foregroundColor: scheme.primary,
                          side: BorderSide(color: scheme.outline),
                        ),
                        child: Text(
                          _skipBn,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                      final save = FilledButton(
                        onPressed: saving ? null : _saveAndContinue,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 52),
                        ),
                        child: saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : Text(
                                _saveContinueBn,
                                textAlign: TextAlign.center,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                      );
                      if (narrow) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            save,
                            const SizedBox(height: 10),
                            skip,
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: skip),
                          const SizedBox(width: 12),
                          Expanded(flex: 2, child: save),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PartnerChoiceCard extends StatelessWidget {
  const _PartnerChoiceCard({
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = selected ? scheme.primaryContainer : scheme.surfaceContainerLow;
    final foreground = selected ? scheme.onPrimaryContainer : scheme.onSurface;
    final border = selected ? scheme.primary : scheme.outlineVariant;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: label,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: border, width: selected ? 2 : 1),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onTap : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: foreground,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Icon(
                      selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                      size: 24,
                      color: selected ? scheme.primary : scheme.outline,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
