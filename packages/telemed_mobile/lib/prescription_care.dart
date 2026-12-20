import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'questionnaire_care.dart' show CareRequest, CareJson;

class TelemedPrescriptionView extends StatefulWidget {
  const TelemedPrescriptionView({super.key, required this.request, required this.english, required this.id, this.onContactDoctor});
  final CareRequest request;
  final bool english;
  final String id;
  final VoidCallback? onContactDoctor;
  @override
  State<TelemedPrescriptionView> createState() => _TelemedPrescriptionViewState();
}

class _TelemedPrescriptionViewState extends State<TelemedPrescriptionView> {
  late Future<CareJson> future = load();
  bool exporting = false;
  Future<CareJson> load() async {
    final rx = await widget.request('GET', '/api/telemed/prescriptions/${widget.id}');
    final details = <String, CareJson>{};
    for (final m in medicines(section(rx, 'data'))) {
      final id = m['catalogMedicineId']?.toString();
      if (id == null || details.containsKey(id)) continue;
      try { details[id] = await widget.request('GET', '/api/telemed/medicine/$id'); } catch (_) {}
    }
    rx['_details'] = details;
    return rx;
  }
  String t(String bn, String en) => widget.english ? en : bn;
  Map section(Map data, String key) => data[key] is Map ? data[key] as Map : {};
  List<Map> medicines(Map data) => (data['medicines'] as List? ?? []).whereType<Map>().toList();
  String dose(Map m) => [m['form'], m['dose'], m['route'], m['frequency'],
    if (m['durationDays'] != null) t('${m['durationDays']} দিন', '${m['durationDays']} days')]
    .whereType<Object>().where((x) => x.toString().isNotEmpty).join(' · ');
  List<String> diagnoses(Map data, String key) =>
    (section(data, 'diagnosis')[key] as List? ?? []).map((x) => x.toString()).toList();
  Future<void> exportPdf(CareJson rx) async {
    if (exporting) return;
    setState(() => exporting = true);
    try {
      final loader = FontLoader('TelemedPdfBengali')
        ..addFont(rootBundle.load('packages/telemed_mobile/assets/NotoSansBengali.ttf'));
      await loader.load();
      final data = section(rx, 'data');
      final p = section(data, 'patient');
      final lines = <String>[
        t('প্রেসক্রিপশন', 'Prescription') + ' · ${rx['version'] ?? ''}',
        rx['doctorName']?.toString() ?? '',
        for (final key in ['animalName','species','breed','ageText','sex']) p[key]?.toString() ?? '',
        for (final e in section(data, 'vitals').entries) '${e.key}: ${e.value}',
        t('রোগ নির্ণয়', 'Diagnosis'),
        ...diagnoses(data, 'tentative'), ...diagnoses(data, 'confirmed'),
        t('ওষুধ', 'Medicines'),
        for (final m in medicines(data)) '${m['name'] ?? ''} · ${dose(m)} · ${m['note'] ?? ''}',
        t('পরামর্শ ও ফলো-আপ', 'Advice and follow-up'),
        data['advice']?.toString() ?? '',
        if (rx['followUpDays'] != null) t('${rx['followUpDays']} দিন পর', 'After ${rx['followUpDays']} days'),
      ];
      final doc = pw.Document();
      const width = 560.0, height = 790.0, margin = 28.0;
      ui.PictureRecorder recorder = ui.PictureRecorder();
      ui.Canvas canvas = ui.Canvas(recorder);
      double y = margin;
      Future<void> finish() async {
        final picture = recorder.endRecording();
        final image = await picture.toImage((width * 2).toInt(), (height * 2).toInt());
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose(); picture.dispose();
        doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(pw.MemoryImage(bytes!.buffer.asUint8List()), fit: pw.BoxFit.fill)));
      }
      canvas.scale(2);
      for (final line in lines.where((x) => x.isNotEmpty)) {
        final chars = line.characters.toList();
        for (var start = 0; start < chars.length; start += 180) {
          final end = (start + 180).clamp(0, chars.length);
          final painter = TextPainter(textDirection: TextDirection.ltr,
            text: TextSpan(text: chars.sublist(start, end).join(), style: const TextStyle(
              fontFamily: 'TelemedPdfBengali', fontSize: 15, height: 1.5).copyWith(color: ThemeData.light().colorScheme.onSurface)))
            ..layout(maxWidth: width - margin * 2);
          if (y + painter.height > height - margin) {
            await finish();
            recorder = ui.PictureRecorder(); canvas = ui.Canvas(recorder)..scale(2); y = margin;
          }
          painter.paint(canvas, Offset(margin, y));
          y += painter.height + 8;
          painter.dispose();
        }
      }
      await finish();
      final bytes = await doc.save();
      await FilePicker.platform.saveFile(fileName: 'prescription-${rx['serial'] ?? widget.id}.pdf',
        type: FileType.custom, allowedExtensions: ['pdf'], bytes: Uint8List.fromList(bytes));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('PDF সংরক্ষণ করা যায়নি।', 'Could not save PDF.'))));
    } finally { if (mounted) setState(() => exporting = false); }
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final s = TelemedTheme.of(context).colorScheme;
    return FutureBuilder<CareJson>(future: future, builder: (context, snap) {
      final rx = snap.data;
      final data = rx == null ? <String, dynamic>{} : section(rx, 'data');
      final patient = section(data, 'patient'), vitals = section(data, 'vitals');
      Widget card(Widget child) => Card(margin: EdgeInsets.zero, color: s.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), side: BorderSide(color: s.outlineVariant)),
        child: Padding(padding: const EdgeInsets.all(14), child: child));
      Widget heading(String text) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: Text(text, style: TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)));
      final fields = [
        (t('প্রাণী', 'Animal'), [patient['animalName'], patient['species']].whereType<Object>().join(' · ')),
        (t('জাত', 'Breed'), patient['breed']?.toString() ?? '—'),
        (t('বয়স', 'Age'), patient['ageText']?.toString() ?? '—'),
        (t('ওজন', 'Weight'), vitals['weightKg'] == null ? '—' : '${vitals['weightKg']} kg'),
      ];
      return Scaffold(appBar: AppBar(centerTitle: false, leading: BackButton(onPressed: () => Navigator.maybePop(context)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(t('প্রেসক্রিপশন', 'Prescription')),
          if (rx != null) Text(t('সংস্করণ ${rx['version']} · সর্বশেষ', 'Version ${rx['version']} · Latest'),
            style: TelemedTheme.of(context).textTheme.labelSmall),
        ]), actions: [if (rx != null) IconButton(tooltip: 'PDF', onPressed: exporting ? null : () => exportPdf(rx),
          icon: const Icon(Icons.download_outlined))]),
        body: snap.connectionState != ConnectionState.done ? const Center(child: CircularProgressIndicator()) :
          snap.hasError || rx == null ? Center(child: TextButton(onPressed: () => setState(() => future = load()),
            child: Text(t('আবার চেষ্টা করুন', 'Retry')))) :
          ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
            card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [CircleAvatar(backgroundColor: s.primaryContainer, child: Text(rx['doctorName']?.toString().characters.firstOrNull ?? '?')),
                const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(rx['doctorName']?.toString() ?? '—', style: TelemedTheme.of(context).textTheme.titleMedium),
                  if (rx['submittedAt'] != null) Text(rx['submittedAt'].toString().split('T').first, style: TelemedTheme.of(context).textTheme.bodySmall),
                ]))]),
              const SizedBox(height: 12),
              LayoutBuilder(builder: (context, c) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (label, value) in fields) SizedBox(width: c.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(14) > 18
                  ? c.maxWidth : (c.maxWidth - 8) / 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: TelemedTheme.of(context).textTheme.labelSmall),
                    Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(
                      border: Border.all(color: s.outlineVariant), borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)), child: Text(value)),
                  ])),
              ])),
            ])),
            heading(t('রোগ নির্ণয়', 'Diagnosis')),
            card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('সন্দেহজনক: ', 'Tentative: ') + (diagnoses(data, 'tentative').join(', ').isEmpty ? '—' : diagnoses(data, 'tentative').join(', '))),
              Text(t('নিশ্চিত: ', 'Confirmed: ') + (diagnoses(data, 'confirmed').join(', ').isEmpty ? '—' : diagnoses(data, 'confirmed').join(', '))),
            ])),
            heading(t('ওষুধ', 'Medicines')),
            card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < medicines(data).length; i++) ...[
                if (i > 0) const Divider(),
                Text(medicines(data)[i]['name']?.toString() ?? '', style: TelemedTheme.of(context).textTheme.titleSmall),
                Text(dose(medicines(data)[i]), style: TelemedTheme.of(context).textTheme.bodySmall),
                if (section(rx, '_details')[medicines(data)[i]['catalogMedicineId']] is Map)
                  Wrap(spacing: 6, children: [
                    if ((section(rx, '_details')[medicines(data)[i]['catalogMedicineId']] as Map)['prescriptionRequired'] == true)
                      Chip(label: Text(t('প্রেসক্রিপশন প্রয়োজন', 'Prescription required'))),
                    for (final (key, label) in [('withdrawalMilkDays', t('দুধ বন্ধ', 'Milk withdrawal')),
                      ('withdrawalMeatDays', t('মাংস বন্ধ', 'Meat withdrawal'))])
                      if ((section(rx, '_details')[medicines(data)[i]['catalogMedicineId']] as Map)[key] != null)
                        Chip(label: Text('$label: ${(section(rx, '_details')[medicines(data)[i]['catalogMedicineId']] as Map)[key]}')),
                  ]),
                if (medicines(data)[i]['note'] != null) Text(medicines(data)[i]['note'].toString()),
              ],
            ])),
            heading(t('পরামর্শ ও ফলো-আপ', 'Advice and follow-up')),
            card(Text([data['advice'], if (rx['followUpDays'] != null) t('${rx['followUpDays']} দিন পর আবার জানান।',
              'Follow up after ${rx['followUpDays']} days.')].whereType<Object>().join(' '))),
          ]),
        bottomNavigationBar: rx == null ? null : SafeArea(minimum: const EdgeInsets.all(TelemedTokens.spaceLG), child: Row(children: [
          Expanded(child: OutlinedButton.icon(onPressed: exporting ? null : () => exportPdf(rx),
            icon: const Icon(Icons.download_outlined), label: const Text('PDF'))),
          if (widget.onContactDoctor != null) ...[const SizedBox(width: 8), Expanded(flex: 2,
            child: FilledButton.icon(onPressed: widget.onContactDoctor, icon: const Icon(Icons.chat_bubble_outline),
              label: Text(t('ডাক্তারকে জানান', 'Contact doctor'))))],
        ])));
    });
  }
}

class TelemedPrescriptionPage extends StatefulWidget {
  const TelemedPrescriptionPage({super.key, required this.request,
    required this.english, required this.consultationId, this.fromAnswers = false});
  final CareRequest request;
  final bool english;
  final String consultationId;
  final bool fromAnswers;
  @override
  State<TelemedPrescriptionPage> createState() => _TelemedPrescriptionPageState();
}

class _TelemedPrescriptionPageState extends State<TelemedPrescriptionPage> {
  bool loading = true, busy = false, failed = false;
  int step = 0;
  CareJson data = {};
  CareJson summary = {};
  final edited = <String>{};
  Timer? saveTimer;
  Future<bool> saveChain = Future.value(true);
  bool saving = false;
  bool verified = false, allowPop = false;
  CareJson terms = {};
  int? followUpDays;
  int chatWindowHours = 24;
  final medicineSearch = TextEditingController();
  Timer? searchTimer;
  int searchGeneration = 0;
  List<CareJson> medicineResults = [];
  bool searchFailed = false;
  String t(String bn, String en) => widget.english ? en : bn;
  String get base => '/api/telemed/service/${widget.consultationId}';
  @override
  void initState() { super.initState(); if (widget.fromAnswers) step = -1; load(); }
  @override
  void dispose() { saveTimer?.cancel(); searchTimer?.cancel(); medicineSearch.dispose(); super.dispose(); }

  Future<void> load() async {
    setState(() { loading = true; failed = false; });
    try {
      final draft = await widget.request('GET', '$base/prescription-draft');
      final s = await widget.request('GET', '$base/patient-summary');
      try { terms = await widget.request('GET', '/api/telemed/clinical-terms'); } catch (_) {}
      if (!mounted) return;
      final saved = draft['draft'];
      setState(() {
        if (saved is Map) {
          followUpDays = (saved['followUpDays'] as num?)?.toInt();
          chatWindowHours = (saved['chatWindowHours'] as num?)?.toInt() ?? 24;
        }
        summary = s;
        data = saved is Map && saved['data'] is Map
          ? jsonDecode(jsonEncode(saved['data'])) as Map<String, dynamic> : {};
        final answers = s['answers'] is Map ? Map<String, dynamic>.from(s['answers'] as Map) : <String, dynamic>{};
        final intake = s['intake'] is Map ? s['intake'] as Map : {};
        final animal = s['animal'] is Map ? s['animal'] as Map : {};
        final species = animal['species'] is Map ? animal['species'] as Map : {};
        final breed = animal['breed'] is Map ? animal['breed'] as Map : {};
        final patient = section('patient');
        final vitals = section('vitals');
        final history = section('history');
        patient.putIfAbsent('ownerName', () => s['ownerName'] ?? '');
        patient.putIfAbsent('animalName', () => animal['name'] ?? answers['animal_name'] ?? '');
        patient.putIfAbsent('species', () => species[widget.english ? 'labelEn' : 'labelBn'] ?? answers['species'] ?? intake['animalType'] ?? '');
        patient.putIfAbsent('breed', () => breed[widget.english ? 'labelEn' : 'labelBn'] ?? animal['breedNote'] ?? answers['breed'] ?? '');
        patient.putIfAbsent('sex', () => animal['sex'] ?? 'UNKNOWN');
        final dob = DateTime.tryParse(animal['dateOfBirth']?.toString() ?? '');
        final years = dob == null ? null : DateTime.now().difference(dob).inDays ~/ 365;
        patient.putIfAbsent('ageText', () => answers['age']?.toString() ?? (years == null ? '' : t('${digits(years)} বছর', '$years years')));
        final weight = num.tryParse(animal['weightKg']?.toString() ?? '');
        if (weight != null) vitals.putIfAbsent('weightKg', () => weight);
        for (final pair in [('weightKg', 'weight_kg'), ('temperatureC', 'temperature_c')]) {
          final value = num.tryParse(answers[pair.$2]?.toString() ?? '');
          if (value != null) vitals.putIfAbsent(pair.$1, () => value);
        }
        history.putIfAbsent('complaint', () => intake['problem'] ?? '');
        final vaccination = animal['lastVaccination'];
        history.putIfAbsent('vaccination', () => [
          if (vaccination is Map && vaccination['name'] is String)
            {'name': vaccination['name'], 'status': 'GIVEN',
              if (vaccination['date'] != null) 'note': vaccination['date'].toString()},
        ]);
        history.putIfAbsent('deworming', () => []);
        data.putIfAbsent('clinicalSigns', () => []);
        data.putIfAbsent('diagnosis', () => {'tentative': [], 'confirmed': []});
        data.putIfAbsent('tests', () => []);
        data.putIfAbsent('medicines', () => []);
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally { if (mounted) setState(() => loading = false); }
  }

  Map<String, dynamic> section(String key) {
    if (data[key] is! Map<String, dynamic>) {
      data[key] = data[key] is Map ? Map<String, dynamic>.from(data[key] as Map) : <String, dynamic>{};
    }
    return data[key] as Map<String, dynamic>;
  }
  Future<bool> save() async {
    saveTimer?.cancel();
    Object? clean(Object? value) {
      if (value is Map) return <String, dynamic>{for (final e in value.entries)
        if (e.value != null && !(e.value is String && (e.value as String).trim().isEmpty)) e.key.toString(): clean(e.value)};
      if (value is List) return value.map(clean).toList();
      return value;
    }
    final snapshot = clean(data) as Map<String, dynamic>;
    final followUp = followUpDays, window = chatWindowHours;
    saveChain = saveChain.then((_) async {
      if (mounted) setState(() => saving = true);
      try {
        await widget.request('PUT', '$base/prescription-draft', {'data': snapshot,
          if (followUp != null) 'followUpDays': followUp, 'chatWindowHours': window});
        return true;
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('সংরক্ষণ করা যায়নি।', 'Could not save draft.'))));
        return false;
      } finally { if (mounted) setState(() => saving = false); }
    });
    return saveChain;
  }
  void changed(String key) {
    edited.add(key);
    if (mounted) setState(() {});
    saveTimer?.cancel();
    saveTimer = Timer(const Duration(milliseconds: 700), save);
  }
  Future<void> next() async {
    if (step == -1) { setState(() => step = 0); return; }
    if (step == 3) { await submit(); return; }
    final patient = section('patient');
    if (step == 0 && ['ownerName','animalName','species','ageText'].any((k) => (patient[k]?.toString().trim() ?? '').isEmpty)) {
      setState(() => error = t('রোগী ও প্রাণীর আবশ্যিক তথ্য পূরণ করুন।', 'Complete the required patient and animal fields.'));
      return;
    }
    if (step == 1 && ((section('history')['complaint']?.toString().trim() ?? '').isEmpty ||
      (list('tentative', group: 'diagnosis').isEmpty && list('confirmed', group: 'diagnosis').isEmpty))) {
      setState(() => error = t('অভিযোগ ও অন্তত একটি রোগ নির্ণয় লিখুন।', 'Enter the complaint and at least one diagnosis.'));
      return;
    }
    if (step == 2 && (list('medicines').isEmpty || list('medicines').whereType<Map>().any((m) =>
      ['name','dose','route','frequency'].any((k) => (m[k]?.toString().trim() ?? '').isEmpty) ||
      m['durationDays'] is! int || (m['durationDays'] as int) < 1 || (m['durationDays'] as int) > 365))) {
      setState(() => error = t('প্রতিটি ওষুধের মাত্রা, পথ, বার ও দিন পূরণ করুন।', 'Complete the dose, route, frequency and duration for each medicine.'));
      return;
    }
    setState(() => busy = true);
    final ok = await save();
    if (mounted) setState(() { busy = false; if (ok) { step++; error = null; verified = false; } });
  }
  Future<void> submit() async {
    if (!verified || busy) return;
    setState(() { busy = true; error = null; });
    final ok = await save();
    if (!ok) { if (mounted) setState(() => busy = false); return; }
    try {
      final result = await widget.request('POST', '$base/prescription-submit', {
        'completeService': false, if (followUpDays != null) 'followUpDays': followUpDays, 'chatWindowHours': chatWindowHours,
      });
      if (mounted) { allowPop = true; Navigator.of(context).pop(result['id']); }
    } catch (_) {
      if (mounted) setState(() { busy = false; error = t('প্রেসক্রিপশন জমা দেওয়া যায়নি। তথ্য যাচাই করে আবার চেষ্টা করুন।',
        'Could not submit the prescription. Check the details and retry.'); });
    }
  }
  String digits(Object value) => widget.english ? value.toString() : value.toString().replaceAllMapped(
    RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
  String latin(String value) => value.replaceAllMapped(RegExp('[০-৯]'), (m) => '০১২৩৪৫৬৭৮৯'.indexOf(m[0]!).toString());
  int fieldVersion = 0;
  String? error;
  Widget field(String group, String key, String label, {bool number = false, String? source}) {
    final values = section(group), c = TelemedTheme.of(context).colorScheme;
    final value = values[key];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
        Text(label, style: TelemedTheme.of(context).textTheme.labelSmall),
        if (group == 'vitals' && key == 'temperatureC')
          InkWell(onTap: convertTemperature, child: Text('F→C', style: TelemedTheme.of(context).textTheme.labelSmall?.copyWith(color: c.primary))),
        if (source != null && value != null && value.toString().isNotEmpty && !edited.contains('$group.$key'))
          Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(
            color: c.secondaryContainer, borderRadius: BorderRadius.circular(10)),
            child: Text(source, style: TelemedTheme.of(context).textTheme.labelSmall?.copyWith(color: c.onSecondaryContainer))),
      ]),
      const SizedBox(height: 4),
      TextFormField(key: ValueKey('$group.$key.$fieldVersion'), initialValue: value == null ? '' : number ? digits(value) : value.toString(),
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        decoration: InputDecoration(isDense: true, contentPadding: const EdgeInsets.all(TelemedTokens.spaceMD),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        onChanged: (raw) {
          final text = raw.trim();
          if (text.isEmpty) { values.remove(key); } else if (number) {
            final n = num.tryParse(latin(text));
            if (n == null) { values.remove(key); } else { values[key] = n; }
          } else { values[key] = text; }
          changed('$group.$key');
        }),
    ]);
  }
  Future<void> convertTemperature() async {
    String input = '';
    final fahrenheit = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t('ফারেনহাইট তাপমাত্রা', 'Temperature in Fahrenheit')),
      content: TextField(key: const ValueKey('fahrenheit'), keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (v) => input = v),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(t('বাতিল', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, input), child: Text(t('রূপান্তর', 'Convert')))]));
    final f = fahrenheit == null ? null : num.tryParse(latin(fahrenheit));
    if (!mounted || f == null) return;
    final value = (f - 32) * 5 / 9;
    if (value < 30 || value > 45) {
      setState(() => error = t('তাপমাত্রা যাচাই করুন।', 'Check the temperature.'));
      return;
    }
    setState(() { section('vitals')['temperatureC'] = double.parse(value.toStringAsFixed(1)); fieldVersion++; changed('vitals.temperatureC'); error = null; });
  }
  Widget sexField() {
    final patient = section('patient');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('লিঙ্গ', 'Sex'), style: TelemedTheme.of(context).textTheme.labelSmall),
      const SizedBox(height: 4),
      DropdownButtonFormField<String>(initialValue: ['MALE','FEMALE','UNKNOWN'].contains(patient['sex']) ? patient['sex'] as String : 'UNKNOWN',
        decoration: InputDecoration(isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        items: [for (final (v, bn, en) in [('MALE','পুরুষ','Male'),('FEMALE','স্ত্রী','Female'),('UNKNOWN','অজানা','Unknown')])
          DropdownMenuItem(value: v, child: Text(t(bn, en)))],
        onChanged: (v) { if (v != null) setState(() { patient['sex'] = v; changed('patient.sex'); }); }),
    ]);
  }
  Widget pair(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(
    crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]));
  Future<void> editPrefill(String group, String key, String label, bool numeric) async {
    if (group == 'history') { await editHistory(); return; }
    if (group == 'patient' && key == 'breed') { await editSpeciesBreed(); return; }
    final values = section(group);
    String value = values[key]?.toString() ?? '';
    final result = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(label), content: TextFormField(initialValue: value,
        keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        onChanged: (v) => value = v),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(t('বাতিল', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, value), child: Text(t('সংরক্ষণ', 'Save')))]));
    if (!mounted || result == null) return;
    final parsed = numeric ? num.tryParse(latin(result.trim())) : null;
    if (numeric && result.trim().isNotEmpty && parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('সংখ্যা লিখুন', 'Enter a number'))));
      return;
    }
    if (result.trim().isEmpty) { values.remove(key); } else { values[key] = numeric ? parsed : result.trim(); }
    changed('$group.$key');
  }
  Future<void> editSpeciesBreed() async {
    final patient = section('patient');
    String species = patient['species']?.toString() ?? '', breed = patient['breed']?.toString() ?? '';
    final ok = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t('প্রজাতি ও জাত','Species and breed')), content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(initialValue: species, decoration: InputDecoration(labelText: t('প্রজাতি','Species')), onChanged: (v) => species = v),
        TextFormField(initialValue: breed, decoration: InputDecoration(labelText: t('জাত','Breed')), onChanged: (v) => breed = v),
      ]), actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t('বাতিল','Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(t('সংরক্ষণ','Save'))),
      ]));
    if (ok == true && mounted) { patient['species'] = species.trim(); patient['breed'] = breed.trim(); changed('patient.breed'); }
  }
  Future<void> editHistory() async {
    final history = section('history');
    String describe(String key) => (history[key] as List? ?? []).whereType<Map>()
      .map((r) => [r['name'], r['note']].whereType<Object>().join(' · ')).join(', ');
    String vaccination = describe('vaccination'), deworming = describe('deworming');
    final ok = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t('টিকা ও কৃমিনাশক','Vaccination and deworming')), content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextFormField(initialValue: vaccination, decoration: InputDecoration(labelText: t('টিকা','Vaccination')), onChanged: (v) => vaccination = v),
        TextFormField(initialValue: deworming, decoration: InputDecoration(labelText: t('কৃমিনাশক','Deworming')), onChanged: (v) => deworming = v),
      ]), actions: [
        TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(t('বাতিল','Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(t('সংরক্ষণ','Save'))),
      ]));
    if (ok == true && mounted) {
      for (final (key, value) in [('vaccination', vaccination), ('deworming', deworming)]) {
        if (value != describe(key)) history[key] = [if (value.trim().isNotEmpty) {'name':value.trim(),'status':'GIVEN'}];
      }
      changed('history');
    }
  }
  Widget prefillStep() {
    final c = TelemedTheme.of(context).colorScheme;
    final patient = section('patient'), vitals = section('vitals'), history = section('history');
    final historyText = [for (final key in ['vaccination','deworming'])
      for (final row in (history[key] as List? ?? []).whereType<Map>())
        [row['name'],row['note']].whereType<Object>().join(' · ')].join(', ');
    final rows = [
      (t('প্রাণীর নাম','Animal name'), patient['animalName']?.toString() ?? '', t('রোগীর নাম / ট্যাগ','Patient name / tag'), 'patient','animalName',false),
      (t('প্রজাতি · জাত','Species · breed'), [patient['species'],patient['breed']].whereType<Object>().join(' · '), t('প্রজাতি, জাত','Species, breed'), 'patient','breed',false),
      (t('বয়স','Age'), patient['ageText']?.toString() ?? '', t('বয়স (বছর)','Age (years)'), 'patient','ageText',false),
      (t('ওজন','Weight'), vitals['weightKg'] == null ? '' : digits(vitals['weightKg']), t('ওজন (কেজি)','Weight (kg)'), 'vitals','weightKg',true),
      (t('তাপমাত্রা','Temperature'), vitals['temperatureC'] == null ? '' : '${digits(vitals['temperatureC'])} °C', t('তাপমাত্রা (°সে)','Temperature (°C)'), 'vitals','temperatureC',true),
      (t('টিকা, কৃমিনাশক','Vaccination, deworming'), historyText, t('ইতিহাস','History'), 'history','complaint',false),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (summary['sample'] == true) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.tertiaryContainer, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: c.onTertiaryContainer), const SizedBox(width: 4),
          Text(t('নমুনা তথ্য — প্রকৃত মান নয়','Sample information — not actual values'),
            style: TelemedTheme.of(context).textTheme.labelSmall?.copyWith(color: c.onTertiaryContainer)),
        ])),
      const SizedBox(height: 14),
      Text(t('রোগীর উত্তর থেকে যা নিজে নিজে ভরেছে','Prefilled from the patient’s answers'),
        style: TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      Container(decoration: BoxDecoration(color: c.surface, border: Border.all(color: c.outlineVariant),
        borderRadius: BorderRadius.circular(TelemedTokens.radiusCard)), padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(children: [for (final (label,value,action,group,key,numeric) in rows) ...[
          InkWell(onTap: () => editPrefill(group,key,action,numeric), child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TelemedTheme.of(context).textTheme.labelSmall),
                Text(value.isEmpty ? '—' : value, style: TelemedTheme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              ])),
              const Icon(Icons.chevron_right, size: 18),
              Expanded(child: Text(action, style: TextStyle(color: c.primary))),
            ]))), Divider(height: 1, color: c.outlineVariant),
        ]])),
      const SizedBox(height: 10),
      Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(color: c.secondaryContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.check, color: c.onSecondaryContainer), const SizedBox(width: 8),
          Expanded(child: Text(t('আপনি যা লিখেছেন তা কখনো বদলাবে না। খালি ঘরই শুধু ভরবে। যেকোনো ঘর আপনি নিজে ঠিক করতে পারবেন।',
            'Your edits are preserved. Only empty fields are filled. You can edit any field.'),
            style: TextStyle(color: c.onSecondaryContainer))),
        ])),
    ]);
  }
  Widget get patientStep {
    final profile = t('প্রোফাইল', 'Profile'), answers = t('প্রশ্নপত্র', 'Questionnaire');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('রোগী ও প্রাণী', 'Patient and animal'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      pair(field('patient','ownerName',t('মালিক','Owner'), source: profile), field('patient','animalName',t('ট্যাগ','Tag'), source: profile)),
      pair(field('patient','species',t('প্রজাতি','Species'), source: profile), field('patient','breed',t('জাত','Breed'), source: answers)),
      pair(sexField(), field('patient','ageText',t('বয়স','Age'), source: profile)),
      Text(t('শারীরিক পরীক্ষা', 'Physical examination'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      pair(field('vitals','temperatureC',t('তাপমাত্রা (°C)','Temperature (°C)'), number: true),
        field('vitals','pulse',t('নাড়ি / মিনিট','Pulse / min'), number: true)),
      pair(field('vitals','respiration',t('শ্বাস / মিনিট','Respiration / min'), number: true),
        field('vitals','weightKg',t('ওজন (কেজি)','Weight (kg)'), number: true, source: profile)),
      Text(t('সবুজ ট্যাগের ঘর রোগীর তথ্য থেকে ভরা। আপনি বদলালে আর মুছবে না।',
        'Fields with a tag come from patient information. Your changes are preserved.'),
        style: TelemedTheme.of(context).textTheme.bodySmall),
    ]);
  }
  List<dynamic> list(String key, {String? group}) {
    final target = group == null ? data : section(group);
    if (target[key] is! List) target[key] = <dynamic>[];
    return target[key] as List;
  }
  List<CareJson> termRows(String key) => (terms[key] as List? ?? []).whereType<Map>().map(CareJson.from).toList();
  Future<CareJson?> chooseTerm(String kind) async {
    final title = kind == 'disease' ? t('রোগ খুঁজুন', 'Search diseases') : kind == 'test' ? t('পরীক্ষা যোগ করুন', 'Add test') : t('লক্ষণ যোগ করুন', 'Add sign');
    return showDialog<CareJson>(context: context, builder: (_) => _PrescriptionTermPicker(
      english: widget.english, title: title,
      search: kind != 'disease' ? null : (q) async {
        final result = await widget.request('GET', '/api/telemed/disease-search?q=${Uri.encodeQueryComponent(q)}');
        return (result['items'] as List? ?? []).whereType<Map>().map((r) => <String, dynamic>{
          'label': r[widget.english ? 'nameEn' : 'nameBn'] ?? r['nameEn'], 'code': r['code'],
        }).toList();
      },
      initial: kind == 'test' ? termRows('tests') : kind == 'sign' ? termRows('signs') : [],
    ));
  }
  Future<void> addTerm(String kind, [String? preset]) async {
    final term = await chooseTerm(kind);
    if (term == null || !mounted) return;
    final label = term['label']?.toString().trim() ?? '';
    if (label.isEmpty) return;
    if (kind == 'disease') {
      final certainty = preset ?? await showDialog<String>(context: context, builder: (dialog) => SimpleDialog(
        title: Text(t('রোগ নির্ণয়ের ধরন', 'Diagnosis certainty')), children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(dialog, 'TENTATIVE'), child: Text(t('সন্দেহজনক', 'Tentative'))),
          SimpleDialogOption(onPressed: () => Navigator.pop(dialog, 'CONFIRMED'), child: Text(t('নিশ্চিত', 'Confirmed'))),
        ]));
      if (certainty == null || !mounted) return;
      setState(() {
        final values = list(certainty == 'TENTATIVE' ? 'tentative' : 'confirmed', group: 'diagnosis');
        if (!values.contains(label)) values.add(label);
        final items = list('items', group: 'diagnosis');
        items.removeWhere((x) => x is Map && x['text'] == label && x['certainty'] == certainty);
        items.add({'certainty': certainty, 'text': label, if (term['code'] != null) 'diseaseCode': term['code']});
        changed('diagnosis');
      });
    } else {
      setState(() { final values = list(kind == 'test' ? 'tests' : 'clinicalSigns'); if (!values.contains(label)) values.add(label); changed(kind); });
    }
  }
  Widget textArea(String group, String key, String label, {int maxLength = 1000}) {
    final values = section(group);
    return TextFormField(key: ValueKey('$group.$key'), initialValue: values[key]?.toString() ?? '', maxLines: 3,
      maxLength: maxLength, decoration: InputDecoration(counterText: '', border: OutlineInputBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)), hintText: label),
      onChanged: (v) { values[key] = v; changed('$group.$key'); });
  }
  Widget heading(String label) => Padding(padding: const EdgeInsets.only(top: 12, bottom: 8),
    child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)));
  Widget diagnosisStep() {
    final signs = list('clinicalSigns'), tests = list('tests');
    final signLabels = termRows('signs').map((r) => r['label']?.toString()).whereType<String>().toList();
    final testLabels = termRows('tests').map((r) => r['label']?.toString()).whereType<String>().toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      heading(t('অভিযোগ ও ইতিহাস', 'Complaint and history')),
      textArea('history', 'complaint', t('প্রধান অভিযোগ', 'Chief complaint')),
      heading(t('ক্লিনিক্যাল লক্ষণ', 'Clinical signs')),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final label in {...signLabels, ...signs.whereType<String>()}) FilterChip(label: Text(label), selected: signs.contains(label),
          onSelected: (v) => setState(() { if (v) { signs.add(label); } else { signs.remove(label); } changed('clinicalSigns'); })),
        ActionChip(label: Text(t('+ যোগ', '+ Add')), onPressed: () => addTerm('sign')),
      ]),
      heading(t('রোগ নির্ণয়', 'Diagnosis')),
      InkWell(onTap: () => addTerm('disease'), child: InputDecorator(
        decoration: InputDecoration(prefixIcon: const Icon(Icons.search), border: OutlineInputBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusControl))),
        child: Text(t('রোগ খুঁজুন…', 'Search diseases…')))),
      for (final certainty in ['tentative','confirmed'])
        for (final name in list(certainty, group: 'diagnosis').whereType<String>().toList())
          ListTile(contentPadding: EdgeInsets.zero, title: Text(name),
            subtitle: Text(certainty == 'tentative' ? t('সন্দেহজনক', 'Tentative') : t('নিশ্চিত', 'Confirmed')),
            trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() {
              list(certainty, group: 'diagnosis').remove(name);
              list('items', group: 'diagnosis').removeWhere((x) => x is Map && x['text'] == name &&
                x['certainty'] == certainty.toUpperCase()); changed('diagnosis');
            }))),
      OutlinedButton.icon(onPressed: () => addTerm('disease', 'CONFIRMED'), icon: const Icon(Icons.add),
        label: Text(t('নিশ্চিত রোগ যোগ করুন', 'Add confirmed disease'))),
      heading(t('পরীক্ষা', 'Tests')),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final label in {...testLabels, ...tests.whereType<String>()}) FilterChip(label: Text(label), selected: tests.contains(label),
          onSelected: (v) => setState(() { if (v) { tests.add(label); } else { tests.remove(label); } changed('tests'); })),
        ActionChip(label: Text(t('+ যোগ', '+ Add')), onPressed: () => addTerm('test')),
      ]),
    ]);
  }
  void searchMedicines(String query) {
    searchTimer?.cancel();
    final generation = ++searchGeneration;
    if (query.trim().length < 2) { setState(() { medicineResults = []; searchFailed = false; }); return; }
    searchTimer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final response = await widget.request('GET', '/api/telemed/medicine-search?q=${Uri.encodeQueryComponent(query.trim())}');
        if (mounted && generation == searchGeneration) setState(() {
          medicineResults = (response['items'] as List? ?? []).whereType<Map>().map(CareJson.from).toList(); searchFailed = false;
        });
      } catch (_) { if (mounted && generation == searchGeneration) setState(() { medicineResults = []; searchFailed = true; }); }
    });
  }
  void addMedicine(CareJson item) {
    setState(() {
      list('medicines').add({'name': item['name'], if (item['id'] != null) 'catalogMedicineId': item['id'],
        if (item['form'] != null) 'form': item['form']});
      medicineSearch.clear(); medicineResults = []; searchGeneration++; searchTimer?.cancel(); changed('medicines');
    });
  }
  Widget medInput(Map med, String key, String label, {bool number = false}) => TextFormField(
    key: ValueKey('${identityHashCode(med)}.$key'), initialValue: med[key] == null ? '' : number ? digits(med[key]) : med[key].toString(),
    keyboardType: number ? TextInputType.number : TextInputType.text,
    decoration: InputDecoration(labelText: label, isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
    onChanged: (v) {
      if (number) { final n = int.tryParse(latin(v)); if (n == null) { med.remove(key); } else { med[key] = n; } }
      else { med[key] = v; }
      changed('medicines');
    });
  Future<void> editRoute(Map med) async {
    String value = med['route']?.toString() ?? '';
    final route = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t('প্রয়োগের পথ', 'Route of administration')),
      content: TextFormField(initialValue: value, onChanged: (v) => value = v),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(t('বাতিল','Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, value.trim()), child: Text(t('সংরক্ষণ','Save')))]));
    if (route != null && route.isNotEmpty && mounted) setState(() { med['route'] = route; changed('medicines'); });
  }
  Future<void> editFollowUp() async {
    String input = followUpDays?.toString() ?? '';
    final result = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t('ফলো-আপ কত দিন পর?', 'Follow up in how many days?')),
      content: TextFormField(initialValue: input, keyboardType: TextInputType.number, onChanged: (v) => input = v),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(t('বাতিল','Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, input), child: Text(t('সংরক্ষণ','Save')))]));
    if (!mounted || result == null) return;
    final days = int.tryParse(latin(result));
    if (result.isNotEmpty && (days == null || days < 1 || days > 365)) {
      setState(() => error = t('১ থেকে ৩৬৫ দিনের মধ্যে দিন।', 'Enter 1 to 365 days.')); return;
    }
    setState(() { followUpDays = days; error = null; changed('followUp'); });
  }
  Future<void> chooseWindow() async {
    final h = await showDialog<int>(context: context, builder: (dialog) => SimpleDialog(
      title: Text(t('চ্যাট খোলা থাকবে', 'Chat window')), children: [
        for (final value in [12,24,36]) SimpleDialogOption(onPressed: () => Navigator.pop(dialog, value),
          child: Text(t('${digits(value)} ঘণ্টা', '$value hours'))),
      ]));
    if (h != null && mounted) setState(() { chatWindowHours = h; changed('chatWindow'); });
  }
  Widget medicineStep() {
    final c = TelemedTheme.of(context).colorScheme;
    final meds = list('medicines');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextField(controller: medicineSearch, onChanged: searchMedicines, decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search), hintText: t('ওষুধ খুঁজুন…', 'Search medicines…'),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)))),
      if (searchFailed) Text(t('অনুসন্ধান ব্যর্থ হয়েছে', 'Search failed'), style: TextStyle(color: c.error)),
      if (medicineResults.isNotEmpty) ConstrainedBox(constraints: const BoxConstraints(maxHeight: 170),
        child: Card(color: c.surface, child: ListView(shrinkWrap: true, children: [
        for (final result in medicineResults) ListTile(
          dense: true,
          title: Text(result['name']?.toString() ?? ''),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (result['generic'] != null) Text(result['generic'].toString()),
            Wrap(spacing: 4, children: [
              if (result['prescriptionRequired'] == true) Chip(label: Text(t('প্রেসক্রিপশন প্রয়োজন', 'Prescription required'))),
              if (result['withdrawalMilkDays'] != null) Chip(label: Text(t('দুধ: ${digits(result['withdrawalMilkDays'])} দিন', 'Milk: ${result['withdrawalMilkDays']} days'))),
              if (result['withdrawalMeatDays'] != null) Chip(label: Text(t('মাংস: ${digits(result['withdrawalMeatDays'])} দিন', 'Meat: ${result['withdrawalMeatDays']} days'))),
              if (result['lastUsed'] != null) Chip(label: Text(t('আগের ডোজ আছে', 'Previous regimen available'))),
            ]),
          ]), onTap: () => addMedicine(result)),
      ]))),
      if (medicineSearch.text.trim().isNotEmpty && medicineResults.isEmpty)
        TextButton(onPressed: () => addMedicine({'name':medicineSearch.text.trim()}),
          child: Text(t('ক্যাটালগ ছাড়া যোগ করুন', 'Add without catalog'))),
      for (final (i, med) in meds.indexed) if (med is Map)
        Padding(padding: const EdgeInsets.only(top: 12), child: Card(color: c.surface, child: Padding(
          padding: const EdgeInsets.all(TelemedTokens.spaceMD), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Expanded(child: Text('${med['name'] ?? ''} · ${med['form'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
              TextButton(onPressed: () => setState(() { meds.removeAt(i); changed('medicines'); }), child: Text(t('সরান','Remove'), style: TextStyle(color: c.error)))]),
            Wrap(spacing: 6, children: [
              for (final (route, bn, en) in [('IM','পেশিতে','Intramuscular'),('IV','শিরায়','Intravenous'),('PO','মুখে','Oral')])
                ChoiceChip(label: Text(t(bn,en)), selected: med['route'] == route,
                  onSelected: (_) => setState(() { med['route'] = route; changed('medicines'); })),
              ActionChip(label: Text(t('অন্য পথ', 'Other route')), onPressed: () => editRoute(med)),
            ]),
            if (med['route'] != null && !['IM','IV','PO',''].contains(med['route']))
              Text(med['route'].toString()),
            const SizedBox(height: 8), Row(children: [
              Expanded(child: medInput(med, 'dose', t('মাত্রা','Dose'))), const SizedBox(width: 6),
              Expanded(child: medInput(med, 'frequency', t('বার','Frequency'))), const SizedBox(width: 6),
              Expanded(child: medInput(med, 'durationDays', t('দিন','Days'), number: true)),
            ]),
          ])))),
      heading(t('পরামর্শ ও ফলো-আপ', 'Advice and follow-up')),
      TextFormField(initialValue: data['advice']?.toString() ?? '', maxLines: 2, maxLength: 1500,
        decoration: InputDecoration(counterText: '', border: OutlineInputBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusControl))),
        onChanged: (v) { data['advice'] = v; changed('advice'); }),
      const SizedBox(height: 10), pair(
        OutlinedButton(onPressed: editFollowUp, child: Text(t('ফলো-আপ: ${followUpDays == null ? '—' : '${digits(followUpDays!)} দিন'}', 'Follow-up: ${followUpDays ?? '—'} days'))),
        OutlinedButton(onPressed: chooseWindow, child: Text(t('চ্যাট: ${digits(chatWindowHours)} ঘণ্টা', 'Chat: $chatWindowHours hours')))),
    ]);
  }
  String routeLabel(Object? route) => switch (route) {
    'IM' => t('পেশিতে', 'Intramuscular'), 'IV' => t('শিরায়', 'Intravenous'), 'PO' => t('মুখে', 'Oral'),
    _ => route?.toString() ?? '',
  };
  Widget reviewStep() {
    final c = TelemedTheme.of(context).colorScheme, p = section('patient'), v = section('vitals');
    final diagnoses = [
      for (final d in list('tentative', group: 'diagnosis')) '$d (${t('সন্দেহজনক','tentative')})',
      for (final d in list('confirmed', group: 'diagnosis')) '$d (${t('নিশ্চিত','confirmed')})',
    ];
    final meds = list('medicines').whereType<Map>().toList();
    final vitals = [
      if (v['temperatureC'] != null) t('তাপমাত্রা ${digits(v['temperatureC'])}°C', 'Temperature ${v['temperatureC']}°C'),
      if (v['pulse'] != null) t('নাড়ি ${digits(v['pulse'])}', 'Pulse ${v['pulse']}'),
      if (v['respiration'] != null) t('শ্বাস ${digits(v['respiration'])}', 'Respiration ${v['respiration']}'),
      if (v['weightKg'] != null) t('ওজন ${digits(v['weightKg'])} কেজি', 'Weight ${v['weightKg']} kg'),
    ].join(' · ');
    final rows = [
      (t('রোগী','Patient'), [for (final k in ['ownerName','animalName','species','ageText']) if (p[k] != null) p[k].toString()].join(' · '), 0),
      (t('পরীক্ষা','Examination'), vitals, 0),
      (t('নির্ণয়','Diagnosis'), diagnoses.join(', '), 1),
      (t('ওষুধ','Medicines'), meds.isEmpty ? '—' : [
        for (final m in meds) [m['name'], m['dose'], routeLabel(m['route']), m['frequency'],
          if (m['durationDays'] != null) '${digits(m['durationDays'])} ${t('দিন','days')}', if (m['note'] != null) m['note']]
          .whereType<Object>().join(' · '),
      ].join('\n'), 2),
      (t('পরামর্শ ও ফলো-আপ','Advice and follow-up'), [
        if ((data['advice']?.toString().isNotEmpty ?? false)) data['advice'].toString(),
        if (followUpDays != null) t('${digits(followUpDays!)} দিন পর', 'After $followUpDays days'),
      ].join(' · '), 2),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), border: Border.all(color: c.outlineVariant)),
        padding: const EdgeInsets.symmetric(horizontal: 14), child: Column(children: [
          for (final (label, value, target) in rows) ...[
            Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TelemedTheme.of(context).textTheme.labelSmall), const SizedBox(height: 4), Text(value.isEmpty ? '—' : value),
              ])),
              TextButton(onPressed: () => setState(() { step = target; verified = false; error = null; fieldVersion++; }),
                child: Text(t('সম্পাদনা','Edit'))),
            ])), Divider(height: 1, color: c.outlineVariant),
          ],
        ])),
      CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
        value: verified, onChanged: (v) => setState(() => verified = v == true),
        title: Text(t('আমি তথ্য যাচাই করেছি। জমা দিলে পরিবর্তন করা যাবে না, সংশোধনে নতুন সংস্করণ হবে।',
          'I have checked the information. Corrections after submission require a new version.'))),
      Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(color: c.secondaryContainer, borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Icons.notifications_outlined, color: c.onSecondaryContainer),
          const SizedBox(width: 8), Expanded(child: Text(t('জমা দিলে প্রেসক্রিপশন কার্ড চ্যাটে যাবে এবং রোগী নোটিফিকেশন পাবেন।',
            'Submitting sends the prescription to chat and notifies the patient.'), style: TextStyle(color: c.onSecondaryContainer)))])),
    ]);
  }
  Widget stepBody() => step == -1 ? prefillStep() : step == 0 ? patientStep : step == 1 ? diagnosisStep() : step == 2 ? medicineStep() : reviewStep();
  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  Widget _buildTelemedContent(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    final labels = [t('রোগী','Patient'),t('নির্ণয়','Diagnosis'),t('ওষুধ','Medicines'),t('জমা','Review')];
    return PopScope(canPop: allowPop || edited.isEmpty, onPopInvokedWithResult: (didPop, _) async {
      if (didPop || busy) return;
      final ok = await save();
      if (ok && mounted) { setState(() => allowPop = true); Navigator.of(context).pop(); }
    }, child: Scaffold(
      appBar: AppBar(centerTitle: false, leading: const BackButton(), title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(step == -1 ? t('প্রেসক্রিপশন শুরু','Start prescription') : t('প্রেসক্রিপশন','Prescription')),
        Text(step == -1 ? t('ধাপ ১ · রোগী ও পরীক্ষা','Step 1 · Patient and examination') : saving ? t('সংরক্ষণ হচ্ছে','Saving draft') : t('খসড়া স্বয়ংক্রিয়ভাবে সংরক্ষিত','Draft saved automatically'),
          style: TelemedTheme.of(context).textTheme.labelSmall),
      ])),
      body: loading ? const Center(child: CircularProgressIndicator()) : failed
        ? Center(child: TextButton(onPressed: load, child: Text(t('আবার চেষ্টা করুন','Retry'))))
        : Column(children: [
          if (step >= 0) ...[Row(children: [for (var i = 0; i < 4; i++) Expanded(child: InkWell(
            onTap: i < step ? () => setState(() { step = i; error = null; }) : null,
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(children: [
              CircleAvatar(radius: 14, backgroundColor: i <= step ? c.primary : c.surfaceContainerHighest,
                foregroundColor: i <= step ? c.onPrimary : c.onSurfaceVariant, child: i < step ? const Icon(Icons.check, size: 16) : Text(digits(i + 1))),
              Text(labels[i], style: TelemedTheme.of(context).textTheme.labelSmall),
            ]))))]),
          Divider(height: 1, color: c.outlineVariant)],
          Expanded(child: ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
            stepBody(),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(error!, style: TextStyle(color: c.error))),
          ])),
          SafeArea(minimum: const EdgeInsets.all(TelemedTokens.spaceLG), child: Row(children: [
            if (step > 0) ...[Expanded(child: OutlinedButton(onPressed: busy ? null : () => setState(() { step--; error = null; }),
              child: Text(t('আগের','Back')))), const SizedBox(width: 8)],
            Expanded(flex: 2, child: FilledButton(onPressed: busy || (step == 3 && !verified) ? null : next,
              child: Text(step == 3 ? t('জমা দিন','Submit') : t('পরের ধাপ','Next step')))),
          ])),
        ])));
  }
}

class _PrescriptionTermPicker extends StatefulWidget {
  const _PrescriptionTermPicker({required this.english, required this.title, required this.initial, this.search});
  final bool english;
  final String title;
  final List<CareJson> initial;
  final Future<List<CareJson>> Function(String)? search;
  @override
  State<_PrescriptionTermPicker> createState() => _PrescriptionTermPickerState();
}
class _PrescriptionTermPickerState extends State<_PrescriptionTermPicker> {
  final input = TextEditingController();
  Timer? timer;
  List<CareJson> results = [];
  int generation = 0;
  bool failed = false;
  String t(String bn, String en) => widget.english ? en : bn;
  @override
  void initState() { super.initState(); results = widget.initial; }
  @override
  void dispose() { timer?.cancel(); input.dispose(); super.dispose(); }
  void query(String q) {
    timer?.cancel();
    final gen = ++generation;
    setState(() { failed = false; if (q.trim().isEmpty) results = widget.initial; });
    if (q.trim().isEmpty) return;
    if (widget.search == null) {
      setState(() => results = widget.initial.where((r) => r['label'].toString().toLowerCase().contains(q.toLowerCase())).toList());
      return;
    }
    timer = Timer(const Duration(milliseconds: 300), () async {
      try { final r = await widget.search!(q); if (mounted && gen == generation) setState(() => results = r); }
      catch (_) { if (mounted && gen == generation) setState(() { failed = true; results = []; }); }
    });
  }
  @override
  Widget build(BuildContext context) => AlertDialog(title: Text(widget.title), content: SizedBox(width: 340, height: 280,
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      TextField(controller: input, autofocus: true, onChanged: query, decoration: InputDecoration(hintText: t('খুঁজুন বা লিখুন', 'Search or enter text'))),
      Expanded(child: ListView(children: [
        for (final row in results) ListTile(title: Text(row['label']?.toString() ?? ''), onTap: () => Navigator.pop(context, row)),
        if (failed) Text(t('অনুসন্ধান ব্যর্থ হয়েছে', 'Search failed')),
      ])),
    ])), actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(t('বাতিল', 'Cancel'))),
      TextButton(onPressed: input.text.trim().isEmpty ? null : () => Navigator.pop(context, {'label': input.text.trim()}),
        child: Text(t('লেখা যোগ করুন', 'Add text'))),
    ]);
}
