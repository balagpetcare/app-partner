import 'package:material_ui/material_ui.dart';

import '../../core/network/partner_api.dart';

class CoverageSelection {
  const CoverageSelection(this.role, this.areaIds);
  final String role;
  final Set<String> areaIds;
}

class PartnerAreaPicker extends StatefulWidget {
  const PartnerAreaPicker({
    super.key,
    required this.api,
    required this.area,
    required this.english,
  });
  final PartnerApi api;
  final Json area;
  final bool english;
  @override
  State<PartnerAreaPicker> createState() => _PartnerAreaPickerState();
}

class _PartnerAreaPickerState extends State<PartnerAreaPicker> {
  late Json view = widget.area;
  late String role = view['role'] as String;
  final selected = <String>{};
  final nodes = <String, Json>{};
  final children = <String, List<Json>>{};
  final loading = <String>{};
  final errors = <String>{};
  bool switching = false;
  String? error;
  String query = '';
  String t(String bn, String en) => widget.english ? en : bn;
  String number(dynamic value) {
    final text = value.toString();
    if (widget.english) return text;
    return text.split('').map((c) {
      final digit = int.tryParse(c);
      return digit == null ? c : '০১২৩৪৫৬৭৮৯'[digit];
    }).join();
  }

  @override
  void initState() {
    super.initState();
    reset(view);
  }

  void reset(Json data) {
    selected.clear();
    nodes.clear();
    children.clear();
    errors.clear();
    loading.clear();
    final items =
        (data['pending'] != null ? data['pendingAreas'] : data['selected'])
            as List? ??
        [];
    for (final item in items.whereType<Map>()) {
      final node = Json.from(item);
      final id = node['id'] as String;
      nodes[id] = node;
      selected.add(id);
    }
    for (final item in (data['districts'] as List? ?? []).whereType<Map>()) {
      nodes[item['id'] as String] = Json.from(item)..['type'] = 'DISTRICT';
    }
  }

  Future<void> changeRole(String next) async {
    if (next == role || switching) return;
    setState(() {
      switching = true;
      error = null;
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/area?role=$next',
      );
      if (!mounted) return;
      setState(() {
        view = data;
        role = next;
        query = '';
        reset(data);
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = t('এলাকা লোড করা যায়নি।', 'Could not load coverage.'),
        );
      }
    } finally {
      if (mounted) setState(() => switching = false);
    }
  }

  Future<void> load(String id) async {
    if (role == 'DOCTOR' || children.containsKey(id) || loading.contains(id)) {
      return;
    }
    setState(() {
      loading.add(id);
      errors.remove(id);
    });
    try {
      final data = await widget.api.request(
        'GET',
        '/api/mobile/partner/area/children?parentId=${Uri.encodeQueryComponent(id)}',
      );
      if (!mounted) return;
      final list = (data['items'] as List? ?? [])
          .whereType<Map>()
          .map((m) => Json.from(m)..['parentId'] = id)
          .toList();
      setState(() {
        children[id] = list;
        for (final a in list) {
          nodes[a['id'] as String] = a;
        }
      });
    } catch (_) {
      if (mounted) setState(() => errors.add(id));
    } finally {
      if (mounted) setState(() => loading.remove(id));
    }
  }

  bool descendant(String id, String ancestor) {
    if ((nodes[id]?['ancestorIds'] as List? ?? []).contains(ancestor)) {
      return true;
    }
    String? current = nodes[id]?['parentId'] as String?;
    for (int i = 0; current != null && i < 8; i++) {
      if (current == ancestor) return true;
      current = nodes[current]?['parentId'] as String?;
    }
    return false;
  }

  bool allowed(String id) {
    final type = nodes[id]?['type'];
    return type == 'DISTRICT' ||
        (role != 'DOCTOR' && (type == 'UPAZILA' || type == 'UNION'));
  }

  void toggle(String id, bool value) {
    setState(() {
      error = null;
      if (!value) {
        selected.remove(id);
        return;
      }
      final limits = view['limits'] as Map? ?? {};
      final district = nodes[id]?['type'] == 'DISTRICT';
      final remaining = selected.where((s) => !descendant(s, id)).toSet();
      final count = remaining
          .where((s) => (nodes[s]?['type'] == 'DISTRICT') == district)
          .length;
      final limit =
          (limits[district ? 'districts' : 'upazilas'] as num?)?.toInt() ?? 0;
      if (count >= limit) {
        error = t('নির্বাচনের সীমা পূর্ণ হয়েছে।', 'Selection limit reached.');
        return;
      }
      selected
        ..clear()
        ..addAll(remaining)
        ..add(id);
    });
  }

  String name(Json node) =>
      (widget.english
              ? node['name'] ?? node['nameBn']
              : node['nameBn'] ?? node['name'])
          .toString();
  String roleName(String r) => switch (r) {
    'DOCTOR' => t('ডাক্তার', 'Doctor'),
    'AI_TECHNICIAN' => t('এআই টেকনিশিয়ান', 'AI technician'),
    _ => t('প্রাণী স্বাস্থ্যকর্মী', 'Animal health worker'),
  };

  Widget nodeTile(String id) {
    final node = nodes[id]!;
    final checked = selected.contains(id);
    final covered = selected.any((s) => descendant(id, s));
    final type = node['type'];
    final canExpand =
        role != 'DOCTOR' && (type == 'DISTRICT' || type == 'UPAZILA');
    final check = Checkbox(
      value: checked || covered,
      onChanged: switching || covered || !allowed(id)
          ? null
          : (v) => toggle(id, v ?? false),
    );
    if (!canExpand) return ListTile(leading: check, title: Text(name(node)));
    return ExpansionTile(
      key: PageStorageKey(id),
      leading: check,
      title: Text(name(node)),
      onExpansionChanged: (expanded) {
        if (expanded) load(id);
      },
      children: [
        if (loading.contains(id)) const LinearProgressIndicator(),
        if (errors.contains(id))
          TextButton(
            onPressed: () => load(id),
            child: Text(t('আবার চেষ্টা করুন', 'Retry')),
          ),
        for (final child in children[id] ?? <Json>[])
          nodeTile(child['id'] as String),
        if (children.containsKey(id) && children[id]!.isEmpty)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(t('অধীন কোনো এলাকা নেই।', 'No subareas available.')),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final roles = (view['roles'] as List? ?? [role])
        .whereType<String>()
        .toList();
    final limits = view['limits'] as Map? ?? {};
    final districts = (view['districts'] as List? ?? [])
        .whereType<Map>()
        .map(Json.from)
        .where(
          (d) => ('${name(d)} ${d['name'] ?? ''}').toLowerCase().contains(
            query.toLowerCase(),
          ),
        )
        .toList();
    final invalid = selected.any(
      (id) => !nodes.containsKey(id) || !allowed(id),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t('সেবার এলাকা', 'Service coverage'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (roles.length > 1) ...[
              DropdownButton<String>(
                value: role,
                isExpanded: true,
                items: [
                  for (final r in roles)
                    DropdownMenuItem(value: r, child: Text(roleName(r))),
                ],
                onChanged: switching
                    ? null
                    : (r) {
                        if (r != null) changeRole(r);
                      },
              ),
              const SizedBox(height: 12),
            ],
            Text(
              role == 'DOCTOR'
                  ? t(
                      'জেলা বাছুন। জেলার সব উপজেলা ও ইউনিয়ন অন্তর্ভুক্ত হবে।',
                      'Select districts to include all their upazilas and unions.',
                    )
                  : t(
                      'জেলা খুলে উপজেলা বা ইউনিয়ন বাছুন। পুরো এলাকাও বাছাই করা যাবে।',
                      'Expand districts to select an upazila or union, or select the whole area.',
                    ),
            ),
            const SizedBox(height: 8),
            Text(
              t('সর্বোচ্চ জেলা ', 'District limit ') +
                  number(limits['districts']) +
                  (role == 'DOCTOR'
                      ? ''
                      : t(', ছোট এলাকা ', ', smaller areas ') +
                            number(limits['upazilas'])),
            ),
            if (view['pending'] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  t(
                    'পরিবর্তন যাচাইাধীন। অনুমোদিত কভারেজ এখনো কার্যকর।',
                    'Changes are under review. Approved coverage remains active.',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              key: ValueKey(role),
              decoration: InputDecoration(
                labelText: t('জেলা খুঁজুন', 'Search districts'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => query = v),
            ),
            const SizedBox(height: 12),
            if (selected.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final id in selected)
                    InputChip(
                      label: Text(nodes[id] == null ? id : name(nodes[id]!)),
                      onDeleted: () => toggle(id, false),
                    ),
                ],
              ),
            if (invalid)
              Text(
                t(
                  'পুরোনো ছোট এলাকা সরিয়ে জেলা বাছুন।',
                  'Remove legacy smaller areas and select districts.',
                ),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (switching) const LinearProgressIndicator(),
            for (final d in districts) nodeTile(d['id'] as String),
            if (districts.isEmpty)
              Text(t('কোনো জেলা পাওয়া যায়নি।', 'No districts found.')),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: switching || invalid
                ? null
                : () => Navigator.pop(
                    context,
                    CoverageSelection(role, {...selected}),
                  ),
            child: Text(t('সংরক্ষণ', 'Save')),
          ),
        ),
      ),
    );
  }
}
