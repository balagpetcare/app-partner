import 'package:material_ui/material_ui.dart';

/// The three ways a doctor serves customers, in display order.
const doctorServiceModes = ['ONLINE_CONSULTATION', 'HOME_VISIT', 'CLINIC_VISIT'];

const _categories = [
  'CONSULTATION',
  'VACCINATION',
  'DEWORMING',
  'SURGERY',
  'TREATMENT',
  'FIELD',
  '',
];

/// Doctor catalog: service mode, then species, then service category.
/// The owner keeps the chosen mode and species so they survive a reload.
class DoctorServiceCatalog extends StatelessWidget {
  const DoctorServiceCatalog({
    super.key,
    required this.english,
    required this.busy,
    required this.services,
    required this.mode,
    required this.species,
    required this.onMode,
    required this.onSpecies,
    required this.onlineBoard,
    required this.modeName,
    required this.categoryName,
    required this.approvalName,
    required this.onAdd,
    required this.onAddCustom,
    required this.onEdit,
    required this.onMedia,
    required this.onRemove,
    required this.onActive,
    required this.onEditClinic,
    required this.onOpenPlan,
    required this.onRequestSpecies,
  });

  final bool english, busy;
  final Map services;
  final String mode;

  /// Null means every species; only the online board lists them all.
  final String? species;
  final ValueChanged<String> onMode;
  final ValueChanged<String?> onSpecies;
  final WidgetBuilder onlineBoard;
  final String Function(String) modeName, categoryName;
  final String Function(Object?) approvalName;
  final void Function(Map catalog, Map species) onAdd;
  final ValueChanged<Map> onAddCustom, onEdit, onMedia, onRemove;
  final void Function(Map offering, bool active) onActive;
  final VoidCallback onEditClinic, onOpenPlan, onRequestSpecies;

  String t(String bn, String en) => english ? en : bn;
  String _label(Map s) =>
      s[english ? 'labelEn' : 'labelBn']?.toString() ?? s['code'].toString();
  List<Map> _list(String key) =>
      (services[key] as List? ?? []).whereType<Map>().toList();

  @override
  Widget build(BuildContext context) {
    final options = _list('gigSpecies');
    final online = mode == 'ONLINE_CONSULTATION';
    final chosen =
        options.where((s) => s['code'] == species).firstOrNull ??
        (online ? null : options.firstOrNull);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('mode-$mode'),
          initialValue: mode,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: t('সেবার মূল ধরন', 'Service type'),
          ),
          items: [
            for (final m in doctorServiceModes)
              DropdownMenuItem(value: m, child: Text(modeName(m))),
          ],
          onChanged: busy ? null : (m) => onMode(m!),
        ),
        const SizedBox(height: 12),
        if (options.isNotEmpty)
          DropdownButtonFormField<String>(
            key: ValueKey('species-$mode-${chosen?['code']}'),
            initialValue: chosen?['code']?.toString() ?? '',
            isExpanded: true,
            decoration: InputDecoration(
              labelText: t('কোন প্রাণীর জন্য', 'For which animal'),
            ),
            items: [
              if (online)
                DropdownMenuItem(
                  value: '',
                  child: Text(t('সব প্রাণী', 'All animals')),
                ),
              for (final s in options)
                DropdownMenuItem(
                  value: s['code'].toString(),
                  child: Text(_label(s), overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: busy ? null : (s) => onSpecies(s == '' ? null : s),
          ),
        const SizedBox(height: 16),
        if (mode == 'HOME_VISIT') _planCard(),
        if (mode == 'CLINIC_VISIT') _clinicCard(),
        if (online)
          onlineBoard(context)
        else if (chosen == null) ...[
          Text(
            t(
              'এখনও কোনো প্রাণীর অনুমোদন নেই।',
              'You have no approved animals yet.',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy ? null : onRequestSpecies,
            icon: const Icon(Icons.verified_outlined),
            label: Text(t('প্রাণীর অনুমোদন নিন', 'Request approval')),
          ),
        ] else
          ..._services(context, chosen),
      ],
    );
  }

  Widget _planCard() => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: ListTile(
      leading: const Icon(Icons.calendar_month_outlined),
      title: Text(t('হোম ভিজিটের শিডিউল', 'Home visit schedule')),
      subtitle: Text(
        t(
          'কোন দিন, কোন সময়, কোন এলাকায় যাবেন',
          'Which day, time and area you visit',
        ),
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: busy ? null : onOpenPlan,
    ),
  );

  Widget _clinicCard() {
    final clinic = services['clinic'] as Map? ?? {};
    final address = clinic['address']?.toString() ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: ListTile(
        leading: const Icon(Icons.local_hospital_outlined),
        title: Text(
          address.isEmpty
              ? t('চেম্বারের ঠিকানা দিন', 'Add your chamber address')
              : clinic['name']?.toString() ?? t('আমার চেম্বার', 'My chamber'),
        ),
        subtitle: Text(
          address.isEmpty
              ? t(
                  'ক্লিনিক সার্ভিস চালু করতে ঠিকানা লাগবে।',
                  'Clinic services need an address.',
                )
              : address,
        ),
        trailing: const Icon(Icons.edit_outlined),
        onTap: busy ? null : onEditClinic,
      ),
    );
  }

  List<Widget> _services(BuildContext context, Map chosen) {
    final code = chosen['code'].toString();
    final catalog = _list('catalog').where((c) => c['mode'] == mode).toList();
    final byId = {for (final c in catalog) c['id']: c};
    final own = _list('offerings').where(
      (o) =>
          o['mode'] == mode && (o['species'] as List? ?? []).contains(code),
    );
    String categoryOf(Map o) =>
        byId[o['catalogId']]?['category']?.toString() ?? '';
    final open = catalog.where(
      (c) => (c['speciesOptions'] as List? ?? []).whereType<Map>().any(
        (s) => s['code'] == code,
      ),
    );
    final theme = Theme.of(context);
    return [
      for (final category in _categories)
        if (own.any((o) => categoryOf(o) == category) ||
            open.any((c) => c['category'] == category)) ...[
          Text(
            category.isEmpty
                ? t('নিজস্ব সেবা', 'Custom services')
                : categoryName(category),
            style: theme.textTheme.titleMedium,
          ),
          for (final o in own.where((o) => categoryOf(o) == category))
            _ownTile(o),
          for (final c in open.where((c) => c['category'] == category))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(c['titleBn'].toString()),
              subtitle: c['minPriceBdt'] == null || c['maxPriceBdt'] == null
                  ? null
                  : Text(
                      t(
                        'ফি ৳${c['minPriceBdt']} – ৳${c['maxPriceBdt']} এর মধ্যে দিন',
                        'Set a fee between ৳${c['minPriceBdt']} and ৳${c['maxPriceBdt']}',
                      ),
                    ),
              trailing: const Icon(Icons.add_circle_outline),
              onTap: busy ? null : () => onAdd(c, chosen),
            ),
          const SizedBox(height: 12),
        ],
      if (own.isEmpty && open.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            t(
              'এই প্রাণীর জন্য ক্যাটালগে কোনো সেবা নেই।',
              'The catalog has no service for this animal.',
            ),
          ),
        ),
      OutlinedButton.icon(
        onPressed: busy ? null : () => onAddCustom(chosen),
        icon: const Icon(Icons.add),
        label: Text(t('নিজস্ব সেবা যোগ করুন', 'Add custom service')),
      ),
    ];
  }

  Widget _ownTile(Map o) {
    final approved = o['approval'] == 'APPROVED';
    final blocked = o['adminHidden'] == true;
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          ListTile(
            title: Text(o['title']?.toString() ?? ''),
            subtitle: Text(
              [
                '৳${o['priceBdt']}',
                blocked
                    ? t('অ্যাডমিন বন্ধ রেখেছেন', 'Blocked by admin')
                    : approvalName(o['approval']),
              ].join(' · '),
            ),
            trailing: PopupMenuButton<ValueChanged<Map>>(
              tooltip: t('সেবার বিকল্প', 'Service options'),
              enabled: !busy,
              onSelected: (action) => action(o),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: onEdit,
                  child: Text(t('ফি ও বিবরণ বদলান', 'Edit fee and details')),
                ),
                PopupMenuItem(
                  value: onMedia,
                  child: Text(t('ছবি ও ভিডিও', 'Media')),
                ),
                PopupMenuItem(
                  value: onRemove,
                  child: Text(t('সেবা সরান', 'Remove service')),
                ),
              ],
            ),
            onTap: busy ? null : () => onEdit(o),
          ),
          SwitchListTile(
            title: Text(t('সেবা চালু', 'Service on')),
            value: approved && !blocked && o['isActive'] == true,
            onChanged: busy || !approved || blocked
                ? null
                : (v) => onActive(o, v),
          ),
        ],
      ),
    );
  }
}
