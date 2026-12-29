/// The technician workspace: five tabs that each keep their own state.
///
/// The shell owns the API client and the language flag so a tab never invents its own. Tabs live in an `IndexedStack`
/// on purpose — a technician switches to stock mid-record and back, and the half-filled form must still be there.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/network/partner_api.dart';
import '../data/technician_api.dart';
import '../data/technician_errors.dart';
import '../data/technician_format.dart';
import '../followup/followup_page.dart';
import '../home/home_page.dart';
import '../jobs/jobs_page.dart';
import '../profile/profile_page.dart';
import '../stock/stock_page.dart';
import '../theme/technician_theme.dart';

class TechnicianShell extends StatefulWidget {
  const TechnicianShell({
    super.key,
    required this.api,
    required this.summary,
    required this.english,
    this.onSignOut,
    this.onOpenDocuments,
    this.onChangeLanguage,
  });

  final PartnerApi api;
  final Json summary;
  final bool english;
  final Future<void> Function()? onSignOut;
  final VoidCallback? onOpenDocuments;
  final VoidCallback? onChangeLanguage;

  @override
  State<TechnicianShell> createState() => _TechnicianShellState();
}

class _TechnicianShellState extends State<TechnicianShell> {
  static const _tabs = [
    (Icons.home_outlined, Icons.home, 'হোম', 'Home'),
    (Icons.assignment_outlined, Icons.assignment, 'কাজ', 'Jobs'),
    (Icons.grass_outlined, Icons.grass, 'স্টক', 'Stock'),
    (Icons.event_available_outlined, Icons.event_available, 'ফলোআপ', 'Follow-up'),
    (Icons.person_outline, Icons.person, 'প্রোফাইল', 'Profile'),
  ];

  late final TechnicianApi _api = TechnicianApi(widget.api);
  late final TechnicianFormat _format = TechnicianFormat(english: widget.english);
  late final TechnicianErrors _errors = TechnicianErrors(english: widget.english);

  int _index = 0;

  /// Bumped when one tab changes something another tab shows: a completed service changes stock, follow-ups and the
  /// home counters, and reloading on the next look is cheaper than keeping a shared store in sync.
  int _jobsRevision = 0;
  int _stockRevision = 0;

  String t(String bn, String en) => widget.english ? en : bn;

  void _openTab(int index) => setState(() => _index = index);

  void _jobsChanged() => setState(() {
    _jobsRevision++;
    _stockRevision++;
  });

  @override
  Widget build(BuildContext context) {
    return TechnicianTheme(
      english: widget.english,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            TechnicianHomePage(
              api: _api,
              format: _format,
              errors: _errors,
              english: widget.english,
              summary: widget.summary,
              revision: _jobsRevision,
              openTab: _openTab,
            ),
            TechnicianJobsPage(
              api: _api,
              format: _format,
              errors: _errors,
              english: widget.english,
              revision: _jobsRevision,
              onChanged: _jobsChanged,
            ),
            TechnicianStockPage(
              api: _api,
              format: _format,
              errors: _errors,
              english: widget.english,
              revision: _stockRevision,
            ),
            TechnicianFollowUpPage(
              api: _api,
              format: _format,
              errors: _errors,
              english: widget.english,
              revision: _jobsRevision,
            ),
            TechnicianProfilePage(
              api: _api,
              summary: widget.summary,
              english: widget.english,
              onSignOut: widget.onSignOut,
              onOpenDocuments: widget.onOpenDocuments,
              onChangeLanguage: widget.onChangeLanguage,
              onOpenTab: _openTab,
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _openTab,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final tab in _tabs)
              NavigationDestination(
                icon: Icon(tab.$1),
                selectedIcon: Icon(tab.$2),
                label: t(tab.$3, tab.$4),
                tooltip: t(tab.$3, tab.$4),
              ),
          ],
        ),
      ),
    );
  }
}
