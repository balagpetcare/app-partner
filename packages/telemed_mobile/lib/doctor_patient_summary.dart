import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';
import 'questionnaire_care.dart' show CareRequest, CareJson;
import 'prescription_care.dart';

class TelemedPatientSummaryPage extends StatefulWidget {
  const TelemedPatientSummaryPage({super.key, required this.request, required this.english,
    required this.consultationId, this.onMoreQuestions, this.onPrescription});
  final CareRequest request;
  final bool english;
  final String consultationId;
  final VoidCallback? onMoreQuestions, onPrescription;
  @override
  State<TelemedPatientSummaryPage> createState() => _TelemedPatientSummaryPageState();
}
class _TelemedPatientSummaryPageState extends State<TelemedPatientSummaryPage> {
  late Future<CareJson> future = load();
  Future<CareJson> load() => widget.request('GET', '/api/telemed/service/${widget.consultationId}/patient-summary');
  String t(String bn, String en) => widget.english ? en : bn;
  String digits(Object x) => widget.english ? x.toString() : x.toString().replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
  Map map(Object? x) => x is Map ? x : {};
  List<Map> list(Object? x) => x is List ? x.whereType<Map>().toList() : [];
  String? label(Object? x) {
    if (x is Map) return x[widget.english ? 'labelEn' : 'labelBn']?.toString();
    return x?.toString();
  }
  String? age(Object? dob) {
    final date = DateTime.tryParse(dob?.toString() ?? '');
    if (date == null) return null;
    final now = DateTime.now();
    final years = now.year - date.year - ((now.month < date.month || (now.month == date.month && now.day < date.day)) ? 1 : 0);
    if (years < 0) return null;
    return t('${digits(years)} বছর', '$years years');
  }
  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    final title = TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);
    Widget panel(Widget child) => Container(width: double.infinity, padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), border: Border.all(color: c.outlineVariant)), child: child);
    return Scaffold(
      appBar: AppBar(centerTitle: false, title: FutureBuilder<CareJson>(future: future, builder: (_, snap) => Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('রোগীর দেওয়া তথ্য', 'Patient information')),
          if (snap.hasData) Text([snap.data!['ownerName'], map(snap.data!['animal'])['name']].whereType<Object>().join(' · '),
            style: TelemedTheme.of(context).textTheme.labelSmall),
        ])), actions: [IconButton(onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close))]),
      body: FutureBuilder<CareJson>(future: future, builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snap.hasError || !snap.hasData) return Center(child: TextButton(onPressed: () => setState(() => future = load()),
          child: Text(t('আবার চেষ্টা করুন', 'Retry'))));
        final data = snap.data!, animal = map(data['animal']), intake = map(data['intake']);
        final fields = [
          (t('প্রজাতি', 'Species'), label(animal['species']) ?? intake['animalType']?.toString()),
          (t('জাত', 'Breed'), label(animal['breed']) ?? animal['breedNote']?.toString()),
          (t('বয়স', 'Age'), age(animal['dateOfBirth'])),
          (t('ওজন', 'Weight'), animal['weightKg'] == null ? null : t('${digits(animal['weightKg'])} কেজি', '${animal['weightKg']} kg')),
        ];
        final vaccine = map(animal['lastVaccination']);
        return ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
          Text(t('প্রাণী', 'Animal'), style: title), const SizedBox(height: 8),
          for (var i = 0; i < 4; i += 2) Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(children: [
            for (var j = i; j < i + 2; j++) ...[
              if (j > i) const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(fields[j].$1, style: TelemedTheme.of(context).textTheme.labelSmall), const SizedBox(height: 4),
                panel(Text(fields[j].$2 ?? '—')),
              ])),
            ],
          ])),
          const SizedBox(height: 8), Text(t('প্রাণীর ইতিহাস (অ্যাপের রেকর্ড)', 'Animal history (app records)'), style: title),
          const SizedBox(height: 8), panel(Row(children: [
            Icon(Icons.shield_outlined, color: c.primary), const SizedBox(width: 8),
            Expanded(child: Text(vaccine.isEmpty ? t('টিকার রেকর্ড নেই', 'No vaccination record') :
              [vaccine['name'], vaccine['date']?.toString().split('T').first].whereType<Object>().join(' · '))),
          ])),
          const SizedBox(height: 16), Text(t('প্রশ্নপত্রের উত্তর', 'Questionnaire answers'), style: title), const SizedBox(height: 8),
          if (list(data['forms']).isEmpty) panel(Text(t('এখনো উত্তর আসেনি', 'No answers yet'))),
          for (final form in list(data['forms'])) Padding(padding: const EdgeInsets.only(bottom: 8), child: panel(Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final item in list(form['items'])) ...[
                Text(item['q']?.toString() ?? '', style: TelemedTheme.of(context).textTheme.labelMedium),
                const SizedBox(height: 4), Text(item['a']?.toString() ?? ''), const Divider(),
              ],
            ]))),
          if (list(data['previous']).isNotEmpty) ...[
            const SizedBox(height: 8), Text(t('আগের প্রেসক্রিপশন', 'Previous prescriptions'), style: title),
            for (final rx in list(data['previous'])) ListTile(
              onTap: rx['id'] == null ? null : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
                TelemedPrescriptionView(request: widget.request, english: widget.english, id: rx['id'].toString()))),
              title: Text(rx['diagnosis']?.toString() ?? rx['serial'].toString()),
              subtitle: Text(rx['submittedAt']?.toString().split('T').first ?? '')),
          ],
        ]);
      }),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(TelemedTokens.spaceLG), child: Row(children: [
        Expanded(child: OutlinedButton.icon(onPressed: widget.onMoreQuestions, icon: const Icon(Icons.list_alt), label: Text(t('আরও প্রশ্ন', 'More questions')))),
        const SizedBox(width: 8),
        Expanded(child: FilledButton.icon(onPressed: widget.onPrescription, icon: const Icon(Icons.assignment_outlined), label: Text(t('প্রেসক্রিপশন শুরু', 'Start prescription')))),
      ]))),
    );
  }
}
