import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:telemed_mobile/telemed_mobile.dart' show openServiceVideo;

import '../../core/network/partner_api.dart';
import '../home/home_visit_plan.dart';
import 'animal_artwork.dart';
import 'partner_area_picker.dart';
import 'doctor_service_base.dart';
import 'doctor_service_catalog.dart';
import 'doctor_approval_forms.dart';
import 'pet_application_status.dart';
import 'pet_batch_application.dart';
import 'photo_review.dart';
import 'professional_profile_overview.dart';
import 'service_configuration.dart';
import 'service_media_manager.dart';

class PartnerWorkspace extends StatefulWidget {
  const PartnerWorkspace({
    super.key,
    required this.api,
    required this.english,
    required this.role,
    required this.openDocuments,
    this.section = 'setup',
  });
  final PartnerApi api;
  final bool english;
  final String role;
  final VoidCallback openDocuments;
  final String section;
  @override
  State<PartnerWorkspace> createState() => _PartnerWorkspaceState();
}

class _PartnerWorkspaceState extends State<PartnerWorkspace> {
  Json profile = {}, area = {}, services = {}, availability = {}, petTrack = {};
  List<Json> petAnimals = [];
  String petSpeciesQuery = '';
  Json emergencyView = {};
  bool loading = true, busy = false;
  String categoryFilter = 'ALL', animalFilter = 'ALL';
  String catalogQuery = '', offeringQuery = '';
  late String catalogMode = switch (widget.section) {
    'home_services' => 'HOME_VISIT',
    'clinic_services' => 'CLINIC_VISIT',
    _ => 'ONLINE_CONSULTATION',
  };
  String? catalogSpecies;
  String? error;
  String t(String bn, String en) => widget.english ? en : bn;
  String get servicePath =>
      widget.role == 'HEALTH_WORKER' ? '/health-worker/services' : '/services';
  Future<Json> get(String path) =>
      widget.api.request('GET', '/api/mobile/partner$path');
  Future<Json> put(String path, Json body) =>
      widget.api.request('PUT', '/api/mobile/partner$path', body: body);

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (widget.section == 'home_plan') return;
    if (mounted) {
      setState(() {
        loading = true;
        error = null;
      });
    }
    try {
      if (widget.section == 'emergency_approval') {
        final result = await get('/doctor/emergency-review');
        if (mounted) setState(() => emergencyView = result);
        return;
      }
      if (widget.section == 'profile' ||
          widget.section.startsWith('profile_')) {
        final result = await get('/public-profile');
        if (mounted) setState(() => profile = result);
        return;
      }
      final results = await Future.wait([
        get('/public-profile'),
        get('/area'),
        get(servicePath),
        get('/availability'),
        if (widget.role == 'DOCTOR' &&
            (showServices || widget.section == 'approvals' ||
                widget.section == 'online_consultation'))
          get('/doctor/pet-track'),
      ]);
      if (!mounted) return;
      setState(() {
        profile = results[0];
        area = results[1];
        services = results[2];
        availability = results[3];
        petTrack = results.length > 4
            ? (results[4]['track'] as Map?)?.cast<String, dynamic>() ?? {}
            : {};
        petAnimals = results.length > 4
            ? (results[4]['animals'] as List? ?? [])
                  .whereType<Map>()
                  .map((a) => Map<String, dynamic>.from(a))
                  .toList()
            : [];
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('তথ্য আনা যায়নি।', 'Could not load data.'),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> save(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      await load();
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is ApiFailure
              ? e.message
              : t('সংরক্ষণ করা যায়নি।', 'Could not save.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<Map<String, String>?> edit(
    String title,
    Map<String, String> labels,
    Map<String, String> initial,
  ) async {
    final values = Map<String, String>.from(initial);
    return Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    for (final entry in labels.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextFormField(
                          initialValue: values[entry.key],
                          decoration: InputDecoration(labelText: entry.value),
                          maxLines:
                              entry.key == 'bio' || entry.key == 'description'
                              ? 3
                              : 1,
                          onChanged: (v) => values[entry.key] = v.trim(),
                        ),
                      ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, values),
                      child: Text(t('সংরক্ষণ', 'Save')),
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

  Future<void> editProfile() async {
    final values = await edit(
      t('প্রোফাইল', 'Profile'),
      {
        'displayName': t('প্রদর্শিত নাম', 'Display name'),
        'bio': t('বায়োডাটা', 'Biography'),
        'experienceYears': t('অভিজ্ঞতা (বছর)', 'Years of experience'),
        'workplaceName': t('কর্মস্থল', 'Workplace'),
        'workplaceAddress': t('কর্মস্থলের ঠিকানা', 'Workplace address'),
      },
      {
        for (final k in [
          'displayName',
          'bio',
          'experienceYears',
          'workplaceName',
          'workplaceAddress',
        ])
          k: profile[k]?.toString() ?? '',
      },
    );
    if (values == null || !mounted) return;
    final years = int.tryParse(values['experienceYears'] ?? '');
    if (years == null ||
        years < 0 ||
        years > 70 ||
        (values['bio']?.length ?? 0) < 30 ||
        (values['displayName']?.length ?? 0) < 2) {
      setState(
        () => error = t(
          'নাম, অন্তত ৩০ অক্ষরের বায়ো ও সঠিক অভিজ্ঞতা দিন।',
          'Enter a name, a 30-character bio and valid years.',
        ),
      );
      return;
    }
    await save(() async {
      await put('/public-profile', {...values, 'experienceYears': years});
    });
  }

  Future<void> education([Map? item]) async {
    final v = await edit(
      t('শিক্ষাগত যোগ্যতা', 'Education'),
      {
        'degree': t('ডিগ্রি', 'Degree'),
        'institute': t('কলেজ বা বিশ্ববিদ্যালয়', 'College or university'),
        'year': t('পাসের বছর (ঐচ্ছিক)', 'Graduation year (optional)'),
      },
      {
        for (final k in ['degree', 'institute', 'year'])
          k: item?[k]?.toString() ?? '',
      },
    );
    if (v == null || !mounted) return;
    final year = int.tryParse(v['year'] ?? '');
    if ((v['degree'] ?? '').isEmpty ||
        (v['institute'] ?? '').isEmpty ||
        ((v['year'] ?? '').isNotEmpty && year == null)) {
      setState(
        () => error = t(
          'ডিগ্রি, প্রতিষ্ঠান ও সঠিক বছর দিন।',
          'Enter a degree, institute and valid year.',
        ),
      );
      return;
    }
    final entries = (profile['education'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Json.from(e))
        .toList();
    final entry = {
      'degree': v['degree'],
      'institute': v['institute'],
      'year': year,
    };
    if (item == null) {
      entries.add(entry);
    } else {
      final index = (profile['education'] as List).indexOf(item);
      if (index < 0) return;
      entries[index] = entry;
    }
    await save(() async {
      await put('/public-profile', {'education': entries});
    });
  }

  bool get setup => widget.section == 'setup';
  bool get showProfile => setup || widget.section == 'profile';
  bool get showAreas => setup || widget.section == 'areas';
  bool get showServices => setup;
  bool get doctorCatalog =>
      widget.role == 'DOCTOR' &&
      const {
        'catalog',
        'online_consultation',
        'home_services',
        'clinic_services',
      }.contains(widget.section);
  bool get showOfferings => showServices || widget.section == 'offerings';

  bool matchesQuery(String query, Iterable<Object?> values) {
    final q = query.trim().toLowerCase();
    return q.isEmpty ||
        values.any((v) => v.toString().toLowerCase().contains(q));
  }

  Widget searchField(String label, ValueChanged<String> onChanged) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextField(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.search),
        border: const OutlineInputBorder(),
      ),
      onChanged: onChanged,
    ),
  );

  Widget catalogSections() {
    final catalog = (services['catalog'] as List? ?? []).whereType<Map>();
    final groups = <String, List<Map>>{};
    for (final item in catalog) {
      final species = (item['species'] as List? ?? []).whereType<String>();
      if (!matchesQuery(catalogQuery, [
        item['titleBn'],
        item['titleEn'],
        categoryName(item['category']?.toString() ?? ''),
        ...species.map(animalName),
      ])) {
        continue;
      }
      for (final animal in species.isEmpty ? [''] : species) {
        groups.putIfAbsent(animal, () => []).add(item);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('প্রাণী অনুযায়ী সেবা খুলুন', 'Browse services by animal'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 12),
        searchField(
          t('সেবা বা প্রাণী খুঁজুন', 'Search services or animals'),
          (v) => setState(() => catalogQuery = v),
        ),
        if (groups.isEmpty)
          Text(t('কোনো মিল পাওয়া যায়নি।', 'No matching services.')),
        for (final group in groups.entries)
          Card(
            child: ExpansionTile(
              key: PageStorageKey('catalog-${group.key}'),
              leading: const Icon(Icons.pets_outlined),
              title: Text(
                group.key.isEmpty
                    ? t('অন্যান্য সেবা', 'Other services')
                    : animalName(group.key),
              ),
              subtitle: Text(
                t(
                  '${group.value.length}টি সেবা',
                  '${group.value.length} services',
                ),
              ),
              children: [
                for (final c in group.value)
                  ListTile(
                    title: Text(
                      (widget.english ? c['titleEn'] : c['titleBn'])
                              ?.toString() ??
                          c['titleBn']?.toString() ??
                          '',
                    ),
                    subtitle: Text(
                      categoryName(c['category']?.toString() ?? ''),
                    ),
                    trailing: Icon(
                      c['alreadyAdded'] == true
                          ? Icons.check_circle_outline
                          : Icons.add_circle_outline,
                    ),
                    onTap: busy
                        ? null
                        : () {
                            if (c['alreadyAdded'] != true) {
                              addService(c);
                              return;
                            }
                            final existing =
                                (services['offerings'] as List? ?? [])
                                    .whereType<Map>()
                                    .where((o) => o['catalogId'] == c['id'])
                                    .firstOrNull;
                            if (existing != null) editOffering(existing);
                          },
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget myServices() {
    final items = (services['offerings'] as List? ?? [])
        .whereType<Map>()
        .where(
          (s) => matchesQuery(offeringQuery, [
            s['title'],
            serviceModeName(s['mode']?.toString() ?? ''),
            ...(s['species'] as List? ?? []).whereType<String>().map(
              animalName,
            ),
          ]),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        searchField(
          t('আমার সেবা খুঁজুন', 'Search my services'),
          (v) => setState(() => offeringQuery = v),
        ),
        if (items.isEmpty)
          Text(t('কোনো সেবা পাওয়া যায়নি।', 'No services found.')),
        for (final s in items)
          Card(
            child: ListTile(
              title: Text(s['title']?.toString() ?? ''),
              subtitle: Text(
                [
                  serviceModeName(s['mode']?.toString() ?? ''),
                  '৳${s['priceBdt'] ?? ''}',
                  if (s['instantPriceBdt'] != null)
                    t(
                      'এখনই কল ৳${s['instantPriceBdt']}',
                      'instant ৳${s['instantPriceBdt']}',
                    ),
                  approvalName(s['approval']),
                  if (s['isActive'] == true)
                    t('চালু', 'Active')
                  else
                    t('বন্ধ', 'Inactive'),
                ].join(' · '),
              ),
              trailing: PopupMenuButton<String>(
                tooltip: t('সেবার বিকল্প', 'Service options'),
                enabled: !busy,
                onSelected: (action) {
                  if (action == 'edit') editOffering(s);
                  if (action == 'media') openServiceMedia(s);
                  if (action == 'remove') removeService(s);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(t('এডিট করুন', 'Edit')),
                  ),
                  PopupMenuItem(
                    value: 'media',
                    child: Text(t('ছবি ও ভিডিও', 'Manage media')),
                  ),
                  PopupMenuItem(
                    value: 'remove',
                    child: Text(t('সেবা সরান', 'Remove service')),
                  ),
                ],
              ),
              onTap: busy ? null : () => editOffering(s),
            ),
          ),
      ],
    );
  }

  /// Species this doctor may price one by one, as decided by the server.
  List<Map> get gigSpecies =>
      (services['gigSpecies'] as List? ?? []).whereType<Map>().toList();

  List<Map> _onlineGigs(String species) =>
      (services['offerings'] as List? ?? [])
          .whereType<Map>()
          .where(
            (o) =>
                o['mode'] == 'ONLINE_CONSULTATION' &&
                (o['species'] as List? ?? []).contains(species),
          )
          .toList();

  /// The catalog service a new online gig for [species] is made from. An item
  /// that names the species wins over a general one.
  Map? _onlineCatalogFor(String species) {
    final matches = (services['catalog'] as List? ?? [])
        .whereType<Map>()
        .where(
          (c) =>
              c['mode'] == 'ONLINE_CONSULTATION' &&
              (c['speciesOptions'] as List? ?? []).whereType<Map>().any(
                (s) => s['code'] == species,
              ),
        )
        .toList();
    return matches
            .where((c) => (c['species'] as List? ?? []).contains(species))
            .firstOrNull ??
        matches.firstOrNull;
  }

  Future<void> _addOnlineGig(Map species) async {
    final catalog = _onlineCatalogFor(species['code'].toString());
    if (catalog == null) {
      setState(
        () => error = t(
          'এই প্রজাতির জন্য ক্যাটালগে অনলাইন সেবা চালু নেই। অ্যাডমিনকে জানান।',
          'The catalog has no online service for this species. Contact the admin.',
        ),
      );
      return;
    }
    await addService(catalog, species);
  }

  /// Online consultation board: one card per approved species, each with its
  /// own fee, details and booking options.
  Widget onlineConsultation() {
    final theme = Theme.of(context);
    final species = gigSpecies
        .where((s) => catalogSpecies == null || s['code'] == catalogSpecies)
        .toList();
    final activeCount = gigSpecies
        .where(
          (s) => _onlineGigs(s['code'].toString()).any(
            (o) =>
                o['isActive'] == true &&
                o['approval'] == 'APPROVED' &&
                o['adminHidden'] != true,
          ),
        )
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          activeCount == 0
              ? t(
                  'কোনো প্রজাতিতে অনলাইন সেবা চালু নেই।',
                  'Online consultation is not enabled for any species yet.',
                )
              : t(
                  '$activeCountটি প্রজাতিতে অনলাইন সেবা চালু',
                  'Online consultation is enabled for $activeCount species',
                ),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          t(
            'প্রতিটি প্রাণীর জন্য “এখনই কল” ও “শিডিউল নিন” এর ফি আলাদা দিতে পারবেন। অনুমোদনের পর গ্রাহক সেই ফি দেখবেন।',
            'Set separate instant and scheduled fees for each animal. Customers see them once approved.',
          ),
        ),
        const SizedBox(height: 12),
        if (gigSpecies.isEmpty)
          Text(
            t(
              'এখনও কোনো প্রজাতির অনুমোদন নেই।',
              'You have no approved species yet.',
            ),
          ),
        for (final s in species) _onlineSpeciesCard(theme, s),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy ? null : () => openServiceSection('approvals'),
          icon: const Icon(Icons.verified_outlined),
          label: Text(
            t('নতুন প্রজাতির অনুমোদন নিন', 'Request another species'),
          ),
        ),
      ],
    );
  }

  Widget _onlineSpeciesCard(ThemeData theme, Map species) {
    final code = species['code'].toString();
    final gigs = _onlineGigs(code);
    final gig =
        gigs.where((o) => o['approval'] == 'APPROVED').firstOrNull ??
        gigs.firstOrNull;
    final name = Text(
      species[widget.english ? 'labelEn' : 'labelBn']?.toString() ?? code,
      style: theme.textTheme.titleMedium,
    );
    if (gig == null) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              name,
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: busy ? null : () => _addOnlineGig(species),
                icon: const Icon(Icons.add),
                label: Text(
                  t('ফি ও বিবরণ সেট করুন', 'Set fee and details'),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final modes = (gig['bookingModes'] as List? ?? []).whereType<String>();
    final scheduled = modes.isEmpty || modes.contains('SCHEDULED');
    final permission = services['instantPermission'] == true;
    final instant = permission && (modes.isEmpty || modes.contains('INSTANT'));
    final approved = gig['approval'] == 'APPROVED';
    final blocked = gig['adminHidden'] == true;
    final pending = gig['pendingEdit'] as Map?;
    final pendingFees = [
      if (pending?['priceBdt'] != null)
        t('শিডিউল ৳${pending!['priceBdt']}', 'scheduled ৳${pending['priceBdt']}'),
      if (pending?['instantPriceBdt'] != null)
        t(
          'এখনই ৳${pending!['instantPriceBdt']}',
          'instant ৳${pending['instantPriceBdt']}',
        ),
    ].join(', ');
    Widget fee(IconData icon, String label, Object? amount) => Row(
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
        Text('৳$amount', style: theme.textTheme.titleLarge),
      ],
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            name,
            const SizedBox(height: 4),
            if (scheduled)
              fee(
                Icons.schedule,
                t('শিডিউল নিন', 'Scheduled'),
                gig['priceBdt'],
              ),
            if (instant)
              fee(
                Icons.bolt,
                t('এখনই কল', 'Instant call'),
                gig['instantPriceBdt'] ?? gig['priceBdt'],
              ),
            Text(
              [
                if (gig['durationMinutes'] != null)
                  t(
                    '${gig['durationMinutes']} মিনিট',
                    '${gig['durationMinutes']} minutes',
                  ),
                blocked
                    ? t('অ্যাডমিন বন্ধ রেখেছেন', 'Blocked by admin')
                    : approvalName(gig['approval']),
                if (pendingFees.isNotEmpty)
                  t(
                    'নতুন ফি ($pendingFees) অনুমোদনের অপেক্ষায়',
                    'New fee ($pendingFees) awaiting approval',
                  ),
              ].join(' · '),
            ),
            if (gig['approval'] == 'REJECTED' && gig['approvalNote'] != null)
              Text(gig['approvalNote'].toString()),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: Text(t('শিডিউল নিন', 'Scheduled')),
                  selected: scheduled,
                  onSelected: busy
                      ? null
                      : (v) => _setBookingModes(gig, v, instant),
                ),
                Tooltip(
                  message: permission
                      ? t('এখনই কল', 'Instant call')
                      : t(
                          'অ্যাডমিনের অনুমতি লাগবে',
                          'Admin permission required',
                        ),
                  child: FilterChip(
                    label: Text(t('এখনই কল', 'Instant call')),
                    selected: instant,
                    onSelected: busy || !permission
                        ? null
                        : (v) => _setBookingModes(gig, scheduled, v),
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('সেবা চালু', 'Service on')),
              value: approved && !blocked && gig['isActive'] == true,
              onChanged: busy || !approved || blocked
                  ? null
                  : (v) => save(() async {
                      await widget.api.request(
                        'PATCH',
                        '/api/mobile/partner/services/${gig['id']}',
                        body: {'isActive': v},
                      );
                    }),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: busy ? null : () => editOffering(gig),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(t('ফি ও বিবরণ বদলান', 'Edit fee and details')),
                ),
                TextButton.icon(
                  onPressed: busy ? null : () => openServiceMedia(gig),
                  icon: const Icon(Icons.perm_media_outlined),
                  label: Text(t('ছবি ও ভিডিও', 'Media')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _setBookingModes(Map gig, bool scheduled, bool instant) async {
    if (!scheduled && !instant) {
      setState(
        () => error = t(
          'অন্তত একটি বুকিংয়ের ধরন চালু রাখুন। সেবা বন্ধ করতে সুইচ ব্যবহার করুন।',
          'Keep at least one booking option. Use the switch to turn the service off.',
        ),
      );
      return;
    }
    await save(() async {
      await widget.api.request(
        'PATCH',
        '/api/mobile/partner/services/${gig['id']}',
        body: {
          'bookingModes': [
            if (scheduled) 'SCHEDULED',
            if (instant) 'INSTANT',
          ],
        },
      );
    });
  }

  /// One species from [options]. A single option is taken without asking.
  Future<Map?> chooseGigSpecies(List<Map> options) async {
    if (options.length == 1) return options.first;
    return showDialog<Map>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(t('কোন প্রজাতির জন্য?', 'For which species?')),
        children: [
          for (final s in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, s),
              child: Text(
                s[widget.english ? 'labelEn' : 'labelBn']?.toString() ??
                    s['code'].toString(),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> uploadMedia(String kind) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (result == null || !mounted) return;
    final bytes = result.files.single.bytes;
    if (bytes == null) return;
    final photo = await reviewPhoto(
      context,
      bytes,
      aspectRatio: kind == 'cover' ? 16 / 9 : 1,
      english: widget.english,
    );
    if (photo == null || !mounted) return;
    await save(() async {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/public-profile/media',
        file: photo,
        type: kind,
      );
    });
  }

  Future<void> profileTags(String key, String title) async {
    final old = (profile[key] as List? ?? []).whereType<String>().join(', ');
    final v = await edit(
      title,
      {'tags': t('কমা দিয়ে আলাদা করুন', 'Separate with commas')},
      {'tags': old},
    );
    if (v == null || !mounted) return;
    await save(() async {
      await put('/public-profile', {
        key: (v['tags'] ?? '')
            .split(',')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      });
    });
  }

  Future<void> profileAddress(String key, String title) async {
    final current = profile[key] as Map? ?? {};
    final v = await edit(
      title,
      {'text': t('ঠিকানা', 'Address')},
      {'text': current['text']?.toString() ?? ''},
    );
    if (v == null || !mounted) return;
    await save(() async {
      await put('/public-profile', {
        key: {
          'districtId': current['districtId'],
          'upazilaId': current['upazilaId'],
          'text': v['text'],
        },
      });
    });
  }

  Future<void> experience([Map? item]) async {
    final keys = ['title', 'organization', 'from', 'to', 'description'];
    final v = await edit(
      t('কর্ম অভিজ্ঞতা', 'Work experience'),
      {
        'title': t('পদবি', 'Job title'),
        'organization': t('প্রতিষ্ঠান', 'Organization'),
        'from': t('শুরুর মাস (YYYY-MM)', 'Start month (YYYY-MM)'),
        'to': t('শেষের মাস (ঐচ্ছিক)', 'End month (optional)'),
        'description': t('বিবরণ', 'Description'),
      },
      {for (final k in keys) k: item?[k]?.toString() ?? ''},
    );
    if (v == null || !mounted) return;
    final entries = (profile['experiences'] as List? ?? [])
        .whereType<Map>()
        .map((e) => Json.from(e))
        .toList();
    final entry = {
      for (final k in keys)
        k:
            (k == 'from' || k == 'to' || k == 'description') &&
                (v[k] ?? '').isEmpty
            ? null
            : v[k],
    };
    if (item == null) {
      entries.add(entry);
    } else {
      final index = (profile['experiences'] as List).indexOf(item);
      if (index < 0) return;
      entries[index] = entry;
    }
    await save(() async {
      await put('/public-profile', {'experiences': entries});
    });
  }

  Future<List<String>?> chooseSpecies(List<String> species) {
    final selected = <String>{};
    final names = {
      'cattle_goat': t('গরু ও ছাগল', 'Cattle and goats'),
      'poultry_duck': t('মুরগি ও হাঁস', 'Poultry and ducks'),
      'pet': t('পোষা প্রাণী', 'Pets'),
    };
    return Navigator.of(context).push<List<String>>(
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, update) => Scaffold(
            appBar: AppBar(
              title: Text(t('প্রাণীর শ্রেণি', 'Animal categories')),
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final s in species)
                  CheckboxListTile(
                    title: Text(names[s] ?? s),
                    value: selected.contains(s),
                    onChanged: (v) => update(() {
                      if (v == true) {
                        selected.add(s);
                      } else {
                        selected.remove(s);
                      }
                    }),
                  ),
                FilledButton(
                  onPressed: selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, selected.toList()),
                  child: Text(t('পরবর্তী', 'Continue')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> editAreas() async {
    final result = await Navigator.of(context).push<CoverageSelection>(
      MaterialPageRoute(
        builder: (_) => PartnerAreaPicker(
          api: widget.api,
          area: {...area, 'role': area['role'] ?? widget.role},
          english: widget.english,
        ),
      ),
    );
    if (result != null && mounted) {
      await save(() async {
        await put('/area', {
          'role': result.role,
          'areaIds': result.areaIds.toList(),
        });
      });
    }
  }

  String categoryName(String key) => switch (key) {
    'CONSULTATION' => t('পরামর্শ', 'Consultation'),
    'SURGERY' => t('অপারেশন', 'Surgery'),
    'TREATMENT' => t('চিকিৎসা', 'Treatment'),
    'VACCINATION' => t('টিকা', 'Vaccination'),
    'DEWORMING' => t('কৃমিনাশক', 'Deworming'),
    'FIELD' => t('মাঠ পর্যায়ের সেবা', 'Field services'),
    _ => key,
  };
  String animalName(String key) => switch (key) {
    'cattle_goat' => t('গরু ও ছাগল', 'Cattle and goats'),
    'poultry_duck' => t('মুরগি ও হাঁস', 'Poultry and ducks'),
    'pet' => t('পোষা প্রাণী', 'Pets'),
    'cat' => t('বিড়াল', 'Cat'),
    'dog' => t('কুকুর', 'Dog'),
    'bird' => t('পাখি', 'Bird'),
    'reptile' => t('সরীসৃপ', 'Reptile'),
    'other_pet' => t('অন্যান্য পোষা প্রাণী', 'Other pets'),
    'rabbit' => t('খরগোশ', 'Rabbit'),
    _ =>
      gigSpecies
              .where((s) => s['code'] == key)
              .firstOrNull?[widget.english ? 'labelEn' : 'labelBn']
              ?.toString() ??
          key,
  };

  String serviceModeName(String mode) => switch (mode) {
    'ONLINE_CONSULTATION' => t('অনলাইন কনসালটেশন', 'Online consultation'),
    'HOME_VISIT' => t('হোম ভিজিট', 'Home visit'),
    'CLINIC_VISIT' => t('ক্লিনিক সার্ভিস', 'Clinic service'),
    'EMERGENCY_CALL' || 'EMERGENCY' => t('জরুরি অনলাইন', 'Emergency online'),
    'EMERGENCY_HOME' => t('জরুরি হোম ভিজিট', 'Emergency home visit'),
    _ => mode,
  };

  Future<void> openServiceControls() async {
    await openServiceSection('service_controls');
  }

  Future<void> openServiceSection(String section) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PartnerWorkspace(
          api: widget.api,
          english: widget.english,
          role: widget.role,
          openDocuments: widget.openDocuments,
          section: section,
        ),
      ),
    );
    if (mounted) await load();
  }

  Widget serviceControls() {
    final offerings = (services['offerings'] as List? ?? [])
        .whereType<Map>()
        .toList();
    final theme = Theme.of(context);
    final modes = offerings.map((o) => o['mode']?.toString() ?? '').toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('কোন সেবা দেবেন?', 'Which services will you provide?'),
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text(
          t(
            'অনুমোদিত সেবা নিজেই চালু বা বন্ধ করুন। একাধিক প্রাণী যুক্ত থাকলে পরিবর্তনটি সবার জন্য প্রযোজ্য। অ্যাডমিন বন্ধ করলে তাঁর অনুমতি লাগবে।',
            'Turn approved services on or off yourself. Changes apply to all listed animals. An admin must release any administrative block.',
          ),
        ),
        const SizedBox(height: 16),
        if (offerings.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                t(
                  'এখনও কোনো সেবা যোগ করা হয়নি। সেবা ও ফি থেকে সেবা যোগ করুন।',
                  'No services yet. Add a service from Services and fees.',
                ),
              ),
            ),
          ),
        for (final mode in modes) ...[
          Row(
            children: [
              Icon(
                mode == 'HOME_VISIT'
                    ? Icons.home_outlined
                    : mode == 'CLINIC_VISIT'
                    ? Icons.local_hospital_outlined
                    : mode.contains('EMERGENCY')
                    ? Icons.bolt_outlined
                    : Icons.videocam_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  serviceModeName(mode),
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in offerings.where((o) => o['mode'] == mode))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item['title']?.toString() ?? '',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (item['species'] as List? ?? [])
                                .whereType<String>()
                                .map(animalName)
                                .join(', '),
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item['adminHidden'] == true
                                ? t('অ্যাডমিন কর্তৃক বন্ধ', 'Blocked by admin')
                                : item['approval'] != 'APPROVED'
                                ? approvalName(item['approval'])
                                : item['isActive'] == true
                                ? t('চালু', 'On')
                                : t('বন্ধ', 'Off'),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      label: item['title']?.toString(),
                      child: Switch(
                        value:
                            item['isActive'] == true &&
                            item['adminHidden'] != true,
                        onChanged:
                            busy ||
                                item['approval'] != 'APPROVED' ||
                                item['adminHidden'] == true
                            ? null
                            : (value) => save(() async {
                                await widget.api.request(
                                  'PATCH',
                                  '/api/mobile/partner/services/${item['id']}',
                                  body: {'isActive': value},
                                );
                              }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  Future<void> applyPetSpecies(String species) async {
    final previous =
        (petTrack['petReviews'] as Map? ?? {})[species] as Map? ?? {};
    final animal = petAnimals
        .where((a) => a['bookingSpecies'] == species)
        .firstOrNull;
    final label = animal == null
        ? animalName(species)
        : (animal[widget.english ? 'labelEn' : 'labelBn']?.toString() ??
              animalName(species));
    final submitted = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PetSpeciesApplicationScreen(
          api: widget.api,
          english: widget.english,
          species: species,
          label: label,
          imageKey: animal?['imageKey']?.toString(),
          previous: previous,
          recent: latestPetApplication(petTrack['petReviews'] as Map? ?? {}),
        ),
      ),
    );
    if (submitted == true && mounted) {
      await load();
      if (mounted) await openPetStatus(species, label);
    }
  }

  Future<void> applyPetBatch() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PetBatchApplicationScreen(
          api: widget.api,
          english: widget.english,
          animals: petAnimals,
          reviews: petTrack['petReviews'] as Map? ?? {},
        ),
      ),
    );
    // A batch can partially succeed even when the doctor goes back.
    if (mounted) await load();
  }

  Future<void> openPetStatus(String species, String label) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PetApplicationStatusScreen(
          api: widget.api,
          english: widget.english,
          species: species,
          label: label,
        ),
      ),
    );
  }

  Widget petApprovals() {
    final reviews = (petTrack['petReviews'] as Map? ?? {});
    final query = petSpeciesQuery.trim().toLowerCase();
    final visibleAnimals = petAnimals.where((animal) {
      final text = [
        animal['labelBn'],
        animal['labelEn'],
        animal['scientificName'],
        ...?animal['aliases'] as List?,
      ].whereType<String>().join(' ').toLowerCase();
      return text.contains(query);
    }).toList();
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              t('পোষা প্রাণীর অনুমোদন', 'Pet species approvals'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              t(
                'একটি বা একাধিক প্রজাতির আবেদন দিন। প্রতিটি প্রজাতি আলাদাভাবে যাচাই হবে।',
                'Apply for one or multiple species. Each species is reviewed separately.',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TextField(
              decoration: InputDecoration(
                labelText: t('প্রজাতি খুঁজুন', 'Search species'),
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
              onChanged: (value) => setState(() => petSpeciesQuery = value),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: visibleAnimals.isEmpty
                ? Text(t('কোনো প্রজাতি পাওয়া যায়নি।', 'No species found.'))
                : Column(
                    children: [
                      for (var i = 0; i < visibleAnimals.length; i += 2)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: petApprovalCard(
                                    visibleAnimals[i],
                                    reviews,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: i + 1 < visibleAnimals.length
                                      ? petApprovalCard(
                                          visibleAnimals[i + 1],
                                          reviews,
                                        )
                                      : const SizedBox.shrink(),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: OutlinedButton.icon(
              onPressed:
                  busy ||
                      petAnimals
                              .where(
                                (a) => canApplyForPetSpecies(
                                  reviews[a['bookingSpecies']] as Map?,
                                ),
                              )
                              .length <
                          2
                  ? null
                  : applyPetBatch,
              icon: const Icon(Icons.playlist_add),
              label: Text(
                t('একাধিক প্রজাতির আবেদন', 'Apply for multiple species'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget petApprovalCard(Json animal, Map reviews) {
    final species = animal['bookingSpecies'] as String;
    final review = reviews[species] as Map?;
    final status = review?['status'];
    final canApply = canApplyForPetSpecies(review);
    final label = switch (status) {
      'ACTIVE' => t('অনুমোদিত', 'Approved'),
      'SUSPENDED' => t('স্থগিত', 'Suspended'),
      'REJECTED' => t('প্রত্যাখ্যাত', 'Rejected'),
      'PENDING_VERIFICATION' =>
        review?['reviewNote'] != null
            ? t('সংশোধন প্রয়োজন', 'Changes requested')
            : t('যাচাই চলছে', 'Under review'),
      _ => t('আবেদন করা হয়নি', 'Not applied'),
    };
    final imageKey = animal['imageKey'];
    final fallback = Icon(
      Icons.pets_outlined,
      color: Theme.of(context).colorScheme.primary,
      size: 32,
    );
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 64,
              child:
                  imageKey is String &&
                      RegExp(r'^[a-z0-9_]{1,80}$').hasMatch(imageKey)
                  ? roundAnimalCategoryPhoto(
                      imageKey,
                      Image.asset(
                        animalArtworkPath(imageKey),
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => fallback,
                      ),
                    )
                  : fallback,
            ),
            const SizedBox(height: 4),
            Text(
              (widget.english ? animal['labelEn'] : animal['labelBn'])
                  .toString(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (review?['reviewNote'] != null)
              Text(
                review!['reviewNote'].toString(),
                textAlign: TextAlign.center,
              ),
            if (review != null)
              TextButton(
                onPressed: () => openPetStatus(
                  species,
                  (widget.english ? animal['labelEn'] : animal['labelBn'])
                      .toString(),
                ),
                child: Text(t('বিস্তারিত দেখুন', 'View details')),
              ),
            if (canApply)
              TextButton(
                onPressed: busy ? null : () => applyPetSpecies(species),
                child: Text(t('আবেদন', 'Apply')),
              ),
          ],
        ),
      ),
    );
  }

  String approvalName(Object? value) => switch (value) {
    'PENDING' => t('অনুমোদনের অপেক্ষায়', 'Awaiting approval'),
    'APPROVED' => t('অনুমোদিত', 'Approved'),
    'REJECTED' => t('অনুমোদিত হয়নি', 'Rejected'),
    _ => value?.toString() ?? '',
  };

  Widget doctorServiceCatalog() => DoctorServiceCatalog(
    english: widget.english,
    busy: busy,
    services: services,
    mode: catalogMode,
    species: catalogSpecies,
    onMode: (m) => setState(() => catalogMode = m),
    onSpecies: (s) => setState(() => catalogSpecies = s),
    onlineBoard: (_) => onlineConsultation(),
    modeName: serviceModeName,
    categoryName: categoryName,
    approvalName: approvalName,
    onAdd: addService,
    onAddCustom: (s) => customService(s),
    onEdit: editOffering,
    onMedia: openServiceMedia,
    onRemove: removeService,
    onActive: (o, v) => save(() async {
      await widget.api.request(
        'PATCH',
        '/api/mobile/partner/services/${o['id']}',
        body: {'isActive': v},
      );
    }),
    onEditClinic: editClinic,
    onOpenPlan: () => openServiceSection('home_plan'),
    onRequestSpecies: () => openServiceSection('approvals'),
  );

  /// Returns whether a chamber address is on file afterwards.
  Future<bool> editClinic() async {
    final clinic = services['clinic'] as Map? ?? {};
    final v = await edit(
      t('চেম্বারের ঠিকানা', 'Chamber address'),
      {
        'name': t('ক্লিনিক বা চেম্বারের নাম (ঐচ্ছিক)', 'Clinic name (optional)'),
        'address': t('পূর্ণ ঠিকানা', 'Full address'),
      },
      {
        'name': clinic['name']?.toString() ?? '',
        'address': clinic['address']?.toString() ?? '',
      },
    );
    if (v == null || !mounted) return false;
    await save(() async {
      await put('/clinic', {
        'name': (v['name'] ?? '').isEmpty ? null : v['name'],
        'address': v['address'] ?? '',
      });
    });
    return mounted && error == null;
  }

  Future<bool> ensureClinic(Object? mode) async =>
      mode != 'CLINIC_VISIT' ||
      widget.role != 'DOCTOR' ||
      ((services['clinic'] as Map?)?['address']?.toString() ?? '')
          .isNotEmpty ||
      await editClinic();

  Future<void> addService([Map? selected, Map? gigFor]) async {
    if (widget.role == 'HEALTH_WORKER') {
      await editWorkerService();
      return;
    }
    final catalog = (services['catalog'] as List? ?? [])
        .whereType<Map>()
        .where((c) => c['alreadyAdded'] != true)
        .toList();
    final item =
        selected ??
        await Navigator.of(context).push<Map>(
          MaterialPageRoute(
            builder: (context) => Scaffold(
              appBar: AppBar(title: Text(t('সেবা বাছুন', 'Choose service'))),
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (catalog.isEmpty)
                    Text(
                      t(
                        'নতুন ক্যাটালগ সেবা নেই।',
                        'No additional catalog services.',
                      ),
                    ),
                  for (final c in catalog)
                    ListTile(
                      title: Text(c['titleBn'] as String),
                      subtitle: Text(
                        '${categoryName(c['category']?.toString() ?? '')} · ${(c['species'] as List? ?? []).whereType<String>().map(animalName).join(', ')}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(context, c),
                    ),
                ],
              ),
            ),
          ),
        );
    if (item == null || !mounted) return;
    if (!await ensureClinic(item['mode']) || !mounted) return;
    if (item['category'] == 'SURGERY') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            item['mode'] == 'CLINIC_VISIT'
                ? t('ক্লিনিকে অপারেশন', 'Clinic surgery')
                : t('হোম ভিজিটে অপারেশন', 'Home surgery'),
          ),
          content: Text(
            t(
              'অপারেশনের সেবা প্রকাশের আগে অ্যাডমিনের অনুমোদন লাগবে।',
              'Surgery needs admin approval before publication.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('ফিরুন', 'Back')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('এগিয়ে যান', 'Continue')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    // A doctor's gig always names one species, so each species gets its own fee.
    var species = gigFor;
    if (widget.role == 'DOCTOR' && species == null) {
      final options = (item['speciesOptions'] as List? ?? [])
          .whereType<Map>()
          .toList();
      if (options.isNotEmpty) {
        species = await chooseGigSpecies(options);
        if (species == null || !mounted) return;
      }
    }
    final configuration = await Navigator.of(context)
        .push<Map<String, dynamic>>(
          MaterialPageRoute(
            builder: (_) => ServiceConfiguration(
              catalog: item,
              species: species,
              instantPermission:
                  species != null && item['mode'] == 'ONLINE_CONSULTATION'
                  ? services['instantPermission'] == true
                  : null,
              baseUrl: widget.api.baseUrl,
              english: widget.english,
              onPlayVideo: playServiceVideo,
            ),
          ),
        );
    if (configuration == null || !mounted) return;
    await save(() async {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/services',
        body: configuration,
      );
    });
    if (!mounted || error != null) return;
    final speciesCode = species?['code'];
    final created = (services['offerings'] as List? ?? [])
        .whereType<Map>()
        .where(
          (o) =>
              o['catalogId'] == item['id'] &&
              (speciesCode == null ||
                  (o['species'] as List? ?? []).contains(speciesCode)),
        )
        .firstOrNull;
    if (created != null) await openServiceMedia(created, optionalStep: true);
  }

  Future<void> editWorkerService([Map? item]) async {
    final v = await edit(
      t('সেবার বিবরণ', 'Service details'),
      {
        'name': t('সেবার নাম', 'Service name'),
        'description': t('সেবার বিবরণ', 'Description'),
        'fee': t('ফি', 'Fee'),
      },
      {
        'name': item?['name']?.toString() ?? '',
        'description': item?['description']?.toString() ?? '',
        'fee': item?['feeBdt']?.toString() ?? '',
      },
    );
    if (v == null || !mounted) return;
    final fee = double.tryParse(v['fee'] ?? '');
    if ((v['name']?.isEmpty ?? true) ||
        (v['description']?.isEmpty ?? true) ||
        fee == null ||
        fee < 0) {
      setState(
        () => error = t(
          'নাম, বিবরণ ও ফি সঠিকভাবে দিন।',
          'Enter a name, description and valid fee.',
        ),
      );
      return;
    }
    await save(() async {
      final existing = (services['services'] as List? ?? [])
          .whereType<Map>()
          .map(
            (s) => {
              'code': s['code'],
              'name': s['name'],
              'feeBdt': s['feeBdt'],
              'active': s['active'],
              if (s['description'] != null) 'description': s['description'],
            },
          )
          .toList();
      final updated = {
        'name': v['name'],
        'description': v['description'],
        'feeBdt': fee,
        'active': item?['active'] ?? true,
        if (item != null) 'code': item['code'],
      };
      if (item == null) {
        existing.add(updated);
      } else {
        final index = existing.indexWhere((s) => s['code'] == item['code']);
        if (index < 0) return;
        existing[index] = updated;
      }
      await put(servicePath, {'services': existing});
    });
  }

  Future<void> customService([Map? forSpecies]) async {
    var doctorMode = catalogMode;
    if (widget.role == 'DOCTOR') {
      if (forSpecies == null) {
        final picked = await showDialog<String>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(t('সেবা কোথায় দেবেন?', 'Where is the service given?')),
            children: [
              for (final m in ['HOME_VISIT', 'CLINIC_VISIT'])
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, m),
                  child: Text(serviceModeName(m)),
                ),
            ],
          ),
        );
        if (picked == null || !mounted) return;
        doctorMode = picked;
      }
      if (!await ensureClinic(doctorMode) || !mounted) return;
    }
    final v = await edit(t('নিজস্ব সেবা', 'Custom service'), {
      'title': t('সেবার নাম', 'Service title'),
      'description': t('সেবার বিবরণ', 'Description'),
      'price': t('ফি (টাকা)', 'Fee (BDT)'),
    }, {});
    if (v == null || !mounted) return;
    final price = double.tryParse(v['price'] ?? '');
    if ((v['title']?.length ?? 0) < 3 ||
        (v['description']?.isEmpty ?? true) ||
        price == null ||
        price < 0) {
      setState(
        () => error = t(
          'নাম, বিবরণ ও সঠিক ফি দিন।',
          'Enter a title, description and valid fee.',
        ),
      );
      return;
    }
    final species = widget.role == 'DOCTOR'
        ? gigSpecies.map((s) => s['code'].toString()).toList()
        : (services['allowedSpecies'] as List? ?? [])
              .whereType<String>()
              .where((s) => ['cattle_goat', 'poultry_duck', 'pet'].contains(s))
              .toList();
    if (species.isEmpty) {
      setState(
        () => error = t(
          'প্রাণীর ধরন অনুমোদিত নেই।',
          'No eligible animal category.',
        ),
      );
      return;
    }
    final List<String>? chosenSpecies;
    if (widget.role == 'DOCTOR') {
      final one = forSpecies ?? await chooseGigSpecies(gigSpecies);
      chosenSpecies = one == null ? null : [one['code'].toString()];
    } else {
      chosenSpecies = await chooseSpecies(species);
    }
    if (chosenSpecies == null || !mounted) return;
    String? mode;
    if (widget.role == 'DOCTOR') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(serviceModeName(doctorMode)),
          content: Text(
            t(
              'নিজস্ব সেবা অ্যাডমিনের অনুমোদনের পর গ্রাহক দেখতে পাবেন।',
              'Customers see a custom service after admin approval.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(t('ফিরুন', 'Back')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(t('জমা দিন', 'Submit')),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      mode = doctorMode;
    } else {
      mode = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(t('সেবার ধরন', 'Delivery mode')),
          children: [
            for (final entry in {
              'ONLINE_CONSULTATION': t('অনলাইন পরামর্শ', 'Online consultation'),
              'HOME_VISIT': t('হোম ভিজিট', 'Home visit'),
              'EMERGENCY_CALL': t('জরুরি কল', 'Emergency call'),
              'EMERGENCY_HOME': t('জরুরি হোম ভিজিট', 'Emergency home visit'),
            }.entries)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, entry.key),
                child: Text(entry.value),
              ),
          ],
        ),
      );
      if (mode == null || !mounted) return;
    }
    await save(() async {
      await widget.api.request(
        'POST',
        '/api/mobile/partner/services',
        body: {
          'title': v['title'],
          'description': v['description'],
          'priceBdt': price,
          'mode': mode,
          'species': chosenSpecies,
        },
      );
    });
  }

  Future<void> playServiceVideo(String assetId) async {
    try {
      final response = await widget.api.request(
        'GET',
        '/api/mobile/service-videos/$assetId/playback',
      );
      final url = response['url'] as String?;
      if (url == null || !await openServiceVideo(Uri.parse(url))) {
        throw const FormatException('Video unavailable');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('ভিডিও চালানো যায়নি।', 'Could not play video.')),
          ),
        );
      }
    }
  }

  Future<void> openServiceMedia(Map item, {bool optionalStep = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ServiceMediaManager(
          api: widget.api,
          offering: item,
          english: widget.english,
          optionalStep: optionalStep,
        ),
      ),
    );
    if (mounted) await load();
  }

  Future<void> removeService(Map item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('সেবা সরাবেন?', 'Remove service?')),
        content: Text(
          t(
            'এই সেবাটি সরানো হবে। আগের বুকিং বা রিভিউ থাকলে সেবাটি নিষ্ক্রিয় রাখা হবে।',
            'This service will be removed from availability. Services with booking or review history will be kept inactive.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('বাতিল', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('সরান', 'Remove')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await save(() async {
      await widget.api.request(
        'DELETE',
        '/api/mobile/partner/services/${item['id']}',
      );
    });
  }

  Future<void> editOffering(Map item) async {
    if (item['catalogId'] != null) {
      final catalog = (services['catalog'] as List? ?? [])
          .whereType<Map>()
          .where((c) => c['id'] == item['catalogId'])
          .firstOrNull;
      // An archived catalog item may no longer appear in the selectable catalog.
      final defaults = item['defaults'] as Map? ?? {};
      final configuration = await Navigator.of(context)
          .push<Map<String, dynamic>>(
            MaterialPageRoute(
              builder: (_) => ServiceConfiguration(
                catalog: catalog ?? {...defaults, 'titleBn': item['title']},
                offering: item,
                instantPermission: item['mode'] == 'ONLINE_CONSULTATION'
                    ? services['instantPermission'] == true
                    : null,
                baseUrl: widget.api.baseUrl,
                english: widget.english,
                onManageMedia: () => openServiceMedia(
                  (services['offerings'] as List? ?? [])
                          .whereType<Map>()
                          .where((o) => o['id'] == item['id'])
                          .firstOrNull ??
                      item,
                ),
                onPlayVideo: playServiceVideo,
              ),
            ),
          );
      if (configuration == null || !mounted) return;
      await save(() async {
        await widget.api.request(
          'PATCH',
          '/api/mobile/partner/services/${item['id']}',
          body: configuration,
        );
      });
      return;
    }
    final v = await edit(
      t('সেবার বিবরণ', 'Service details'),
      {
        'title': t('নাম', 'Title'),
        'description': t('বিবরণ', 'Description'),
        'price': t('ফি', 'Fee'),
      },
      {
        'title': item['title']?.toString() ?? '',
        'description': item['description']?.toString() ?? '',
        'price': item['priceBdt']?.toString() ?? '',
      },
    );
    if (v == null || !mounted) return;
    final price = double.tryParse(v['price'] ?? '');
    if (price == null || price < 0 || (v['title']?.length ?? 0) < 3) {
      setState(
        () =>
            error = t('নাম ও ফি সঠিকভাবে দিন।', 'Enter a valid title and fee.'),
      );
      return;
    }
    await save(() async {
      await widget.api.request(
        'PATCH',
        '/api/mobile/partner/services/${item['id']}',
        body: {
          'title': v['title'],
          'description': v['description'],
          'priceBdt': price,
        },
      );
    });
  }

  String missingLabel(String code) => switch (code) {
    'VERIFICATION' => t('প্রশাসকের অনুমোদন', 'Admin approval'),
    'PROFILE' => t('নাম, বায়ো ও অভিজ্ঞতা', 'Name, biography and experience'),
    'AREA' => t('সেবার এলাকা', 'Service area'),
    'SERVICES' => t('অনুমোদিত সক্রিয় সেবা', 'Approved active service'),
    _ => code.startsWith('DOCUMENT:') ? code.substring(9) : code,
  };

  Future<void> openProfileSection(String section) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PartnerWorkspace(
          api: widget.api,
          english: widget.english,
          role: widget.role,
          section: section == 'services' || section == 'areas'
              ? section
              : 'profile_$section',
          openDocuments: widget.openDocuments,
        ),
      ),
    );
    if (mounted) await load();
  }

  Future<void> editBio() async {
    final values = await edit(
      t('নাম ও বায়ো', 'Name and biography'),
      {
        'displayName': t('প্রদর্শিত নাম', 'Display name'),
        'bio': t('পেশাগত বায়ো', 'Professional biography'),
        'experienceYears': t('অভিজ্ঞতা (বছর)', 'Years of experience'),
      },
      {
        for (final k in ['displayName', 'bio', 'experienceYears'])
          k: profile[k]?.toString() ?? '',
      },
    );
    if (values == null || !mounted) return;
    final years = int.tryParse(values['experienceYears'] ?? '');
    if (years == null ||
        years < 0 ||
        years > 70 ||
        (values['bio']?.length ?? 0) < 30 ||
        (values['displayName']?.length ?? 0) < 2) {
      setState(
        () => error = t(
          'নাম, অন্তত ৩০ অক্ষরের বায়ো ও সঠিক অভিজ্ঞতা দিন।',
          'Enter a name, a 30-character bio and valid years.',
        ),
      );
      return;
    }
    await save(() async {
      await put('/public-profile', {...values, 'experienceYears': years});
    });
  }

  Future<void> editWorkplace() async {
    final values = await edit(
      t('কর্মস্থল', 'Workplace'),
      {
        'workplaceName': t('কর্মস্থলের নাম', 'Workplace name'),
        'workplaceAddress': t('কর্মস্থলের ঠিকানা', 'Workplace address'),
      },
      {
        'workplaceName': profile['workplaceName']?.toString() ?? '',
        'workplaceAddress': profile['workplaceAddress']?.toString() ?? '',
      },
    );
    if (values == null || !mounted) return;
    await save(() async {
      await put('/public-profile', values);
    });
  }

  String get profileTitle => switch (widget.section) {
    'profile_bio' => t('নাম ও বায়ো', 'Name and biography'),
    'profile_photo' => t('প্রোফাইল ছবি', 'Profile photo'),
    'profile_cover' => t('কভার ছবি', 'Cover photo'),
    'profile_education' => t('শিক্ষাগত যোগ্যতা', 'Education'),
    'profile_experience' => t('কর্ম অভিজ্ঞতা', 'Work experience'),
    'profile_languages' => t('ভাষা', 'Languages'),
    'profile_specialities' => t('বিশেষজ্ঞতা', 'Specialities'),
    'profile_addresses' => t('কর্মস্থল ও ঠিকানা', 'Workplace and addresses'),
    'profile_visibility' => t('গ্রাহককে তথ্য দেখানো', 'Customer visibility'),
    _ => t('পেশাগত প্রোফাইল', 'Professional profile'),
  };

  Widget profileDetails() {
    Widget action(
      IconData icon,
      String title,
      String subtitle,
      VoidCallback onTap,
    ) => ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: busy ? null : onTap,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        Text(profileTitle, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        if (widget.section == 'profile_bio')
          Card(
            child: action(
              Icons.badge_outlined,
              profile['displayName']?.toString() ?? '',
              profile['bio']?.toString() ??
                  t('বায়ো যোগ করুন', 'Add a biography'),
              editBio,
            ),
          ),
        if (widget.section == 'profile_photo' ||
            widget.section == 'profile_cover') ...[
          Builder(
            builder: (context) {
              final kind = widget.section == 'profile_photo'
                  ? 'photo'
                  : 'cover';
              final preview = ProfessionalProfileOverview(
                profile: profile,
                api: widget.api,
                english: widget.english,
                open: (_) {},
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: AspectRatio(
                      aspectRatio: kind == 'photo' ? 1 : 2.8,
                      child: preview.media(
                        kind,
                        fallback: ColoredBox(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: Icon(
                            kind == 'photo'
                                ? Icons.person_outline
                                : Icons.image_outlined,
                            size: 40,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(mediaStatus((profile[kind] as Map?)?['status'])),
                  if ((profile[kind] as Map?)?['note'] != null)
                    Text((profile[kind] as Map)['note'].toString()),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: busy ? null : () => uploadMedia(kind),
                    icon: const Icon(Icons.upload_outlined),
                    label: Text(t('ছবি বাছুন', 'Choose photo')),
                  ),
                ],
              );
            },
          ),
        ],
        if (widget.section == 'profile_education') ...[
          for (final e
              in (profile['education'] as List? ?? []).whereType<Map>())
            Card(
              child: action(
                Icons.school_outlined,
                e['degree']?.toString() ?? '',
                [e['institute'], e['year']].where((v) => v != null).join(' · '),
                () => education(e),
              ),
            ),
          FilledButton.icon(
            onPressed: busy ? null : () => education(),
            icon: const Icon(Icons.add),
            label: Text(t('ডিগ্রি যোগ করুন', 'Add degree')),
          ),
        ],
        if (widget.section == 'profile_experience') ...[
          for (final e
              in (profile['experiences'] as List? ?? []).whereType<Map>())
            Card(
              child: action(
                Icons.work_outline,
                e['title']?.toString() ?? '',
                e['organization']?.toString() ?? '',
                () => experience(e),
              ),
            ),
          FilledButton.icon(
            onPressed: busy ? null : () => experience(),
            icon: const Icon(Icons.add),
            label: Text(t('অভিজ্ঞতা যোগ করুন', 'Add experience')),
          ),
        ],
        if (widget.section == 'profile_languages' ||
            widget.section == 'profile_specialities')
          Card(
            child: action(
              widget.section == 'profile_languages'
                  ? Icons.translate
                  : Icons.medical_information_outlined,
              profileTitle,
              (profile[widget.section == 'profile_languages'
                                  ? 'languages'
                                  : 'specialities']
                              as List? ??
                          [])
                      .join(', ')
                      .isEmpty
                  ? t('এখনও যোগ করা হয়নি', 'Nothing added yet')
                  : (profile[widget.section == 'profile_languages'
                                ? 'languages'
                                : 'specialities']
                            as List)
                        .join(', '),
              () => profileTags(
                widget.section == 'profile_languages'
                    ? 'languages'
                    : 'specialities',
                profileTitle,
              ),
            ),
          ),
        if (widget.section == 'profile_addresses')
          Card(
            child: Column(
              children: [
                action(
                  Icons.business_outlined,
                  t('কর্মস্থল', 'Workplace'),
                  profile['workplaceName']?.toString() ?? '',
                  editWorkplace,
                ),
                for (final key in ['presentAddress', 'permanentAddress'])
                  action(
                    Icons.location_on_outlined,
                    key == 'presentAddress'
                        ? t('বর্তমান ঠিকানা', 'Present address')
                        : t('স্থায়ী ঠিকানা', 'Permanent address'),
                    (profile[key] as Map?)?['text']?.toString() ?? '',
                    () => profileAddress(
                      key,
                      key == 'presentAddress'
                          ? t('বর্তমান ঠিকানা', 'Present address')
                          : t('স্থায়ী ঠিকানা', 'Permanent address'),
                    ),
                  ),
              ],
            ),
          ),
        if (widget.section == 'profile_visibility')
          Card(
            child: Column(
              children: [
                for (final entry in {
                  'workplace': t('কর্মস্থল', 'Workplace'),
                  'experience': t('অভিজ্ঞতা', 'Experience'),
                  'education': t('শিক্ষা', 'Education'),
                  'address': t('ঠিকানা', 'Address'),
                  'languages': t('ভাষা', 'Languages'),
                }.entries)
                  SwitchListTile(
                    title: Text(entry.value),
                    value:
                        (profile['visibility'] as Map?)?[entry.key] as bool? ??
                        true,
                    onChanged: busy
                        ? null
                        : (v) => save(() async {
                            await put('/public-profile', {
                              'visibility': {entry.key: v},
                            });
                          }),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  String mediaStatus(Object? status) => switch (status) {
    'APPROVED' => t('অনুমোদিত · ছবি বদলান', 'Approved · Replace photo'),
    'PENDING' => t('যাচাইাধীন', 'In review'),
    'REJECTED' => t('আবার ছবি দিন', 'Upload a replacement'),
    _ => t('ছবি যোগ করুন', 'Add a photo'),
  };

  @override
  Widget build(BuildContext context) {
    if (widget.section == 'home_plan') {
      return HomeVisitPlanPage(api: widget.api, english: widget.english);
    }
    final ready = (availability['readiness'] as List? ?? []).whereType<Map>();
    if (widget.section == 'emergency_approval') {
      if (!loading && error == null) {
        return DoctorEmergencyApplicationScreen(
          api: widget.api,
          english: widget.english,
          view: emergencyView,
          onSubmitted: load,
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: Text(t('জরুরি সেবার অনুমোদন', 'Emergency approval')),
        ),
        body: SafeArea(
          child: Center(
            child: loading
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error ??
                            t(
                              'তথ্য পাওয়া যায়নি।',
                              'Could not load information.',
                            ),
                      ),
                      TextButton(
                        onPressed: load,
                        child: Text(t('আবার চেষ্টা করুন', 'Retry')),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }
    if (widget.section == 'profile' || widget.section.startsWith('profile_')) {
      return Scaffold(
        appBar: AppBar(title: Text(profileTitle)),
        body: SafeArea(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null && profile.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(error!),
                      TextButton(
                        onPressed: load,
                        child: Text(t('আবার চেষ্টা করুন', 'Retry')),
                      ),
                    ],
                  ),
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: widget.section == 'profile'
                        ? ProfessionalProfileOverview(
                            profile: profile,
                            api: widget.api,
                            english: widget.english,
                            open: openProfileSection,
                          )
                        : profileDetails(),
                  ),
                ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        actions: [
          if (widget.section == 'service_controls')
            IconButton(
              tooltip: t('হালনাগাদ', 'Refresh'),
              onPressed: busy || loading ? null : load,
              icon: const Icon(Icons.refresh),
            ),
        ],
        title: Text(switch (widget.section) {
          'profile' => t('পেশাগত প্রোফাইল', 'Professional profile'),
          'areas' => t('সেবার এলাকা', 'Service areas'),
          'services' => t('সেবা ও ফি', 'Services and fees'),
          'offerings' => t('আমার চলমান সেবা', 'My services'),
          'catalog' => t('সেবা ক্যাটালগ', 'Service catalog'),
          'approvals' => t('সেবা অনুমোদন', 'Service approvals'),
          'service_controls' => t('সেবা চালু / বন্ধ', 'Service availability'),
          'online_consultation' ||
          'home_services' ||
          'clinic_services' => t('সেবা ক্যাটালগ', 'Service catalog'),
          _ => t('পার্টনার সেটআপ', 'Partner setup'),
        }),
      ),
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (error != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(error!),
                          ),
                        ),
                      if (setup)
                        Text(
                          t('সেবা চালুর প্রস্তুতি', 'Service setup'),
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      const SizedBox(height: 12),
                      if (widget.section == 'services') ...[
                        for (final entry in {
                          if (widget.role == 'DOCTOR')
                            'online_consultation': t(
                              'অনলাইন কনসালটেশন',
                              'Online consultation',
                            ),
                          if (widget.role == 'DOCTOR')
                            'home_services': t('হোম ভিজিট', 'Home visit'),
                          if (widget.role == 'DOCTOR')
                            'clinic_services': t(
                              'ক্লিনিক সার্ভিস',
                              'Clinic service',
                            ),
                          if (widget.role == 'DOCTOR')
                            'home_plan': t(
                              'হোম ভিজিটের শিডিউল',
                              'Home visit schedule',
                            ),
                          'offerings': t('আমার চলমান সেবা', 'My services'),
                          if (widget.role == 'AI_TECHNICIAN')
                            'catalog': t('সেবা ক্যাটালগ', 'Service catalog'),
                          if (widget.role == 'DOCTOR')
                            'approvals': t(
                              'প্রজাতির অনুমোদন',
                              'Species approvals',
                            ),
                          if (widget.role == 'DOCTOR')
                            'emergency_approval': t(
                              'জরুরি সেবার অনুমোদন',
                              'Emergency approval',
                            ),
                          if (widget.role == 'DOCTOR')
                            'service_controls': t(
                              'সেবা চালু / বন্ধ',
                              'Service availability',
                            ),
                          'areas': t('সেবার এলাকা', 'Service areas'),
                        }.entries)
                          Card(
                            child: ListTile(
                              title: Text(entry.value),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => openServiceSection(entry.key),
                            ),
                          ),
                      ],
                      if (widget.role == 'DOCTOR' && (showProfile || showAreas))
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              t(
                                'পেশাগত তথ্য বা সেবার এলাকা বদলালে পুনরায় যাচাই না হওয়া পর্যন্ত সেবা সাময়িক বন্ধ থাকবে।',
                                'Changing professional details or service areas pauses services until they are reviewed again.',
                              ),
                            ),
                          ),
                        ),
                      if (widget.role == 'DOCTOR' && showServices)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.tune),
                            title: Text(
                              t('সেবা চালু / বন্ধ', 'Service availability'),
                            ),
                            subtitle: Text(
                              t(
                                'অনলাইন ও হোম ভিজিটের সেবা পরিচালনা করুন',
                                'Manage online and home visit services',
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: busy ? null : openServiceControls,
                          ),
                        ),
                      if (widget.section == 'service_controls')
                        serviceControls(),
                      if (doctorCatalog) doctorServiceCatalog(),
                      if (widget.role == 'DOCTOR' && showServices)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              t(
                                'নতুন সেবা ও ফি পরিবর্তন যাচাইয়ের জন্য যাবে। সাধারণ ফি বদলালে প্রোফাইল পুনরায় যাচাই পর্যন্ত সেবা বন্ধ থাকবে।',
                                'New services and fee changes require review. Changing general fees pauses services until the profile is reviewed.',
                              ),
                            ),
                          ),
                        ),
                      if (showProfile || showAreas)
                        Card(
                          child: Column(
                            children: [
                              if (showProfile)
                                ListTile(
                                  title: Text(t('বায়োডাটা', 'Biography')),
                                  subtitle: Text(
                                    profile['displayName'] as String? ?? '',
                                  ),
                                  trailing: const Icon(Icons.edit_outlined),
                                  onTap: busy ? null : editProfile,
                                ),
                              if (showAreas)
                                ListTile(
                                  title: Text(
                                    t('সেবার এলাকা', 'Service areas'),
                                  ),
                                  subtitle: Text(
                                    (area['pending'] != null
                                            ? t(
                                                'পরিবর্তন যাচাইাধীন · ',
                                                'Changes under review · ',
                                              )
                                            : '') +
                                        (area['selected'] as List? ?? [])
                                            .whereType<Map>()
                                            .map((a) => a['nameBn'])
                                            .join(', '),
                                  ),
                                  trailing: const Icon(
                                    Icons.location_on_outlined,
                                  ),
                                  onTap: busy ? null : editAreas,
                                ),
                              if (setup)
                                ListTile(
                                  title: Text(
                                    t('সেবা ও ফি', 'Services and fees'),
                                  ),
                                  subtitle: Text(
                                    t(
                                      'ক্যাটালগ থেকে সেবা যোগ করুন',
                                      'Add a service',
                                    ),
                                  ),
                                  trailing: const Icon(Icons.add),
                                  onTap: busy
                                      ? null
                                      : widget.role == 'DOCTOR'
                                      ? () => openServiceSection('catalog')
                                      : addService,
                                ),
                              if (setup)
                                ListTile(
                                  title: Text(
                                    t('পরিচয় যাচাই', 'Identity verification'),
                                  ),
                                  trailing: const Icon(Icons.chevron_right),
                                  onTap: busy ? null : widget.openDocuments,
                                ),
                            ],
                          ),
                        ),
                      if (showAreas && widget.role == 'DOCTOR') ...[
                        const SizedBox(height: 12),
                        DoctorServiceBaseCard(
                          area: area,
                          api: widget.api,
                          english: widget.english,
                        ),
                      ],
                      if (widget.section == 'profile') ...[
                        const SizedBox(height: 16),
                        for (final entry in {
                          'photo': t('প্রোফাইল ছবি', 'Profile photo'),
                          'cover': t('কভার ছবি', 'Cover photo'),
                        }.entries)
                          Card(
                            child: ListTile(
                              leading: const Icon(
                                Icons.add_photo_alternate_outlined,
                              ),
                              title: Text(entry.value),
                              subtitle: Text(
                                (profile[entry.key] as Map?)?['status']
                                        ?.toString() ??
                                    '',
                              ),
                              trailing: const Icon(Icons.upload_outlined),
                              onTap: busy ? null : () => uploadMedia(entry.key),
                            ),
                          ),
                        Text(
                          t('শিক্ষাগত যোগ্যতা', 'Education'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        for (final e
                            in (profile['education'] as List? ?? [])
                                .whereType<Map>())
                          Card(
                            child: ListTile(
                              title: Text(e['degree']?.toString() ?? ''),
                              subtitle: Text(
                                '${e['institute'] ?? ''} · ${e['year'] ?? ''}',
                              ),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: busy ? null : () => education(e),
                            ),
                          ),
                        TextButton.icon(
                          onPressed: busy ? null : () => education(),
                          icon: const Icon(Icons.add),
                          label: Text(t('ডিগ্রি যোগ করুন', 'Add degree')),
                        ),
                        Text(
                          t('কর্ম অভিজ্ঞতা', 'Work experience'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        for (final e
                            in (profile['experiences'] as List? ?? [])
                                .whereType<Map>())
                          Card(
                            child: ListTile(
                              title: Text(e['title']?.toString() ?? ''),
                              subtitle: Text(
                                e['organization']?.toString() ?? '',
                              ),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: busy ? null : () => experience(e),
                            ),
                          ),
                        TextButton.icon(
                          onPressed: busy ? null : () => experience(),
                          icon: const Icon(Icons.add),
                          label: Text(t('অভিজ্ঞতা যোগ করুন', 'Add experience')),
                        ),
                        for (final entry in {
                          'languages': t('ভাষা', 'Languages'),
                          'specialities': t('বিশেষজ্ঞতা', 'Specialities'),
                        }.entries)
                          Card(
                            child: ListTile(
                              title: Text(entry.value),
                              subtitle: Text(
                                (profile[entry.key] as List? ?? []).join(', '),
                              ),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: busy
                                  ? null
                                  : () => profileTags(entry.key, entry.value),
                            ),
                          ),
                        for (final entry in {
                          'presentAddress': t(
                            'বর্তমান ঠিকানা',
                            'Present address',
                          ),
                          'permanentAddress': t(
                            'স্থায়ী ঠিকানা',
                            'Permanent address',
                          ),
                        }.entries)
                          Card(
                            child: ListTile(
                              title: Text(entry.value),
                              subtitle: Text(
                                (profile[entry.key] as Map?)?['text']
                                        ?.toString() ??
                                    '',
                              ),
                              trailing: const Icon(Icons.edit_outlined),
                              onTap: busy
                                  ? null
                                  : () =>
                                        profileAddress(entry.key, entry.value),
                            ),
                          ),
                        Text(
                          t('গ্রাহককে তথ্য দেখানো', 'Customer visibility'),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        for (final entry in {
                          'workplace': t('কর্মস্থল', 'Workplace'),
                          'experience': t('অভিজ্ঞতা', 'Experience'),
                          'education': t('শিক্ষা', 'Education'),
                          'address': t('ঠিকানা', 'Address'),
                          'languages': t('ভাষা', 'Languages'),
                        }.entries)
                          SwitchListTile(
                            title: Text(entry.value),
                            value:
                                (profile['visibility'] as Map?)?[entry.key]
                                    as bool? ??
                                true,
                            onChanged: busy
                                ? null
                                : (v) => save(() async {
                                    await put('/public-profile', {
                                      'visibility': {entry.key: v},
                                    });
                                  }),
                          ),
                      ],
                      if (showOfferings && widget.role != 'HEALTH_WORKER')
                        TextButton.icon(
                          onPressed: busy ? null : customService,
                          icon: const Icon(Icons.add),
                          label: Text(
                            t('নিজস্ব সেবা যোগ করুন', 'Add custom service'),
                          ),
                        ),
                      if (showOfferings && widget.role != 'HEALTH_WORKER') ...[
                        if (widget.section == 'offerings') ...[
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => openServiceSection('catalog'),
                                icon: const Icon(Icons.menu_book_outlined),
                                label: Text(t('ক্যাটালগ', 'Catalog')),
                              ),
                              if (widget.role == 'DOCTOR')
                                OutlinedButton.icon(
                                  onPressed: openServiceControls,
                                  icon: const Icon(Icons.tune),
                                  label: Text(t('চালু / বন্ধ', 'Availability')),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                        ],
                        myServices(),
                      ],
                      if (showOfferings && widget.role == 'HEALTH_WORKER')
                        for (final s
                            in (services['services'] as List? ?? [])
                                .whereType<Map>())
                          ListTile(
                            title: Text(s['name']?.toString() ?? ''),
                            subtitle: Text('${s['feeBdt'] ?? ''} BDT'),
                            trailing: const Icon(Icons.edit_outlined),
                            onTap: busy ? null : () => editWorkerService(s),
                          ),
                      if ((setup || widget.section == 'approvals') &&
                          widget.role == 'DOCTOR') ...[
                        petApprovals(),
                        const SizedBox(height: 16),
                      ],
                      if ((setup || widget.section == 'catalog') &&
                          widget.role == 'AI_TECHNICIAN')
                        catalogSections(),
                      if (setup)
                        for (final r in ready)
                          if (r['role'] == widget.role)
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r['ready'] == true
                                          ? t(
                                              'অনলাইন হওয়ার জন্য প্রস্তুত',
                                              'Ready to go online',
                                            )
                                          : t(
                                              'যাচাই ও প্রোফাইলের কাজ বাকি আছে।',
                                              'Profile or verification steps remain.',
                                            ),
                                    ),
                                    for (final m
                                        in (r['missing'] as List? ?? [])
                                            .whereType<String>())
                                      Text('• ${missingLabel(m)}'),
                                  ],
                                ),
                              ),
                            ),
                      if (setup)
                        SwitchListTile(
                          title: Text(t('অনলাইন', 'Online')),
                          value: availability['online'] == true,
                          onChanged: busy
                              ? null
                              : (v) => save(() async {
                                  await put('/availability/online', {
                                    'online': v,
                                  });
                                }),
                        ),
                      if (busy) const LinearProgressIndicator(),
                      if (widget.section != 'service_controls' &&
                          widget.section != 'approvals')
                        TextButton(
                          onPressed: busy ? null : load,
                          child: Text(t('হালনাগাদ', 'Refresh')),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
