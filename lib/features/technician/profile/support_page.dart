/// Support, to the extent the app can actually serve it to a technician.
///
/// The customer support routes (`/api/mobile/support/tickets*`) are guarded by the customer module guard, so a
/// technician account is refused there; `/api/mobile/support/help` is not, and it is what this screen reads. That leaves
/// one real channel — the support mailbox — and no ticket flow. Only what the payload carries is drawn: no fabricated
/// phone number, no button that cannot reach the server.
library;

import 'package:material_ui/material_ui.dart';

import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../theme/technician_theme.dart';
import '../widgets/technician_forms.dart';
import '../widgets/technician_indicators.dart';

class TechnicianSupportPage extends StatefulWidget {
  const TechnicianSupportPage({super.key, required this.api, required this.english});

  final TechnicianApi api;
  final bool english;

  @override
  State<TechnicianSupportPage> createState() => _TechnicianSupportPageState();
}

class _TechnicianSupportPageState extends State<TechnicianSupportPage> {
  Json? _help;
  String? _error;
  bool _loading = true;

  String t(String bn, String en) => widget.english ? en : bn;

  late final TechnicianErrors _errors = TechnicianErrors(english: widget.english);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _error = null);
    try {
      final help = await widget.api.supportHelp();
      if (!mounted) return;
      setState(() {
        _help = help;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _errors.of(error).text(widget.english);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        title: Text(t('সাহায্য', 'Help')),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(TelemedTokens.spaceLG),
            children: [
              if (_loading)
                const TechnicianLoadingList(rows: 2)
              else if (_error != null)
                TechnicianErrorState(
                  message: _error!,
                  onRetry: _load,
                  retryLabel: t('আবার চেষ্টা করুন', 'Try again'),
                )
              else ...[
                TechnicianSectionTitle(t('যোগাযোগ', 'Contact')),
                TechnicianCard(child: _contact(theme)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _contact(ThemeData theme) {
    final email = textOf(mapOf(_help?['contact'])['email']);
    if (email == null) {
      return Text(
        t('তথ্য নেই', 'No data'),
        style: TechnicianText.form.copyWith(color: theme.hintColor),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('ইমেইলে লিখুন', 'Write to us'),
          style: TechnicianText.form.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: TelemedTokens.spaceXS),
        SelectableText(
          email,
          style: TechnicianText.form.copyWith(color: theme.colorScheme.primary),
        ),
      ],
    );
  }
}
