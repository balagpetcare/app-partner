import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'telemed_tokens.g.dart';
import 'telemed_theme.dart';
import 'prescription_pdf.dart';
import 'prescription_verify.dart';

import 'questionnaire_care.dart' show CareRequest, CareJson;

/// One field the prescription API rejected, with the Bengali reason.
typedef CareFieldError = ({String path, String message});

/// Field-level rejections carried by the host app's own exception type.
///
/// Both apps throw their own class — `ApiException` in app-user, `ApiFailure` in app-partner — and both
/// carry the server's `details` map, but this package cannot import either without depending on them.
/// Read the shape structurally so one implementation serves both; an exception without `details` simply
/// yields no field errors.
List<CareFieldError> careFieldErrors(Object error) {
  Object? details;
  try {
    details = (error as dynamic).details;
  } catch (_) {
    return const [];
  }
  if (details is! Map) return const [];
  final out = <CareFieldError>[];
  final fields = details['fields'];
  if (fields is List) {
    for (final row in fields) {
      if (row is Map && row['path'] is String && row['message'] is String) {
        out.add((path: row['path'] as String, message: row['message'] as String));
      }
    }
  }
  // `fieldErrors` is Zod's shallow flatten: only the top-level section ("vitals", "patient"). It is the
  // fallback for an older server that has no `fields` list, so a section without a precise entry still
  // marks something instead of nothing.
  final fieldErrors = details['fieldErrors'];
  if (fieldErrors is Map) {
    for (final entry in fieldErrors.entries) {
      final path = entry.key.toString();
      if (out.any((e) => e.path == path || e.path.startsWith('$path.'))) continue;
      final messages = entry.value;
      if (messages is List && messages.isNotEmpty) {
        out.add((path: path, message: messages.first.toString()));
      }
    }
  }
  return out;
}

/// Order the vitals are listed in, both in the wizard and on the printed sheet.
const _vitalOrder = ['temperatureC', 'pulse', 'respiration', 'weightKg'];

String _vitalLabel(bool english, String key) => switch (key) {
  'temperatureC' => english ? 'Temperature' : 'তাপমাত্রা',
  'pulse' => english ? 'Pulse' : 'নাড়ি',
  'respiration' => english ? 'Respiration' : 'শ্বাস',
  'weightKg' => english ? 'Weight' : 'ওজন',
  _ => key,
};

String _vitalUnit(bool english, String key) => switch (key) {
  'temperatureC' => '°C',
  'weightKg' => english ? 'kg' : 'কেজি',
  _ => english ? '/min' : '/মিনিট',
};

/// How a vital was judged. LOW/HIGH read as "low/high" for a temperature and as "slow/fast" for a
/// count, which is how a clinician says it out loud.
String statusLabel(bool english, String key, String status) {
  final counted = key != 'temperatureC';
  return switch ((status, counted)) {
    ('LOW', false) => english ? 'Low' : 'কম',
    ('HIGH', false) => english ? 'High' : 'বেশি',
    ('LOW', true) => english ? 'Slow' : 'ধীর',
    ('HIGH', true) => english ? 'Fast' : 'দ্রুত',
    ('NORMAL', _) => english ? 'Normal' : 'স্বাভাবিক',
    _ => status,
  };
}

String _fmtNum(Object? value, bool english) {
  if (value == null) return '';
  final text = value.toString();
  return english ? text : text.replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
}

/// Bengali/English label for a stored sex code, used everywhere sex is shown (app view and PDF) so
/// an English enum never leaks into a Bengali prescription.
String sexLabel(bool english, Object? sex) {
  final raw = sex?.toString().trim() ?? '';
  final normalized = normalizeSex(raw);
  return switch (normalized) {
    'MALE' => english ? 'Male' : 'পুরুষ',
    'FEMALE' => english ? 'Female' : 'স্ত্রী',
    _ => english ? 'Unknown' : 'অজানা',
  };
}

/// Normalises a profile or questionnaire sex value to MALE / FEMALE, or null when it is not usable
/// (empty or unknown). Questionnaire answers may be Bengali ("পুরুষ"/"স্ত্রী"); the animal record
/// stores the English enum.
String? normalizeSex(Object? sex) {
  final s = sex?.toString().trim() ?? '';
  if (s.isEmpty) return null;
  final upper = s.toUpperCase();
  if (upper == 'MALE' || s == 'পুরুষ') return 'MALE';
  if (upper == 'FEMALE' || s == 'স্ত্রী' || s == 'মহিলা') return 'FEMALE';
  return null;
}

/// A duration in months as "X মাস" / "X বছর Y মাস" (or the English equivalent). The questionnaire's
/// age answer (`g_age`) is stored in months.
String ageMonthsLabel(int months, {required bool english}) {
  String n(int x) => english ? '$x' : _fmtNum(x, false);
  if (months < 12) return english ? '$months months' : '${n(months)} মাস';
  final years = months ~/ 12, rest = months % 12;
  if (rest == 0) return english ? '$years years' : '${n(years)} বছর';
  return english ? '$years years $rest months' : '${n(years)} বছর ${n(rest)} মাস';
}

/// The dosage forms the prescription UI distinguishes (R4). Keyword matching because the catalogue's
/// `dosageForm` free text is varied ("Tablet (Enteric Coated)", "Powder for Suspension", "IM/IV Injection").
enum DosageKind { tablet, bolus, capsule, syrup, suspension, drops, injection, powder, ointment, spray, solution, other }

const _formOrder = DosageKind.values;

/// Classifies a catalogue `dosageForm` string into one of the UI kinds. A null/blank form returns
/// [DosageKind.other]; callers must still ask the doctor to choose a form for a medicine that has none.
DosageKind dosageKind(String? form) {
  final f = (form ?? '').toLowerCase().trim();
  if (f.isEmpty) return DosageKind.other;
  bool has(String s) => f.contains(s);
  if (has('drop')) return DosageKind.drops;
  if (has('syrup')) return DosageKind.syrup;
  if (has('suspension')) return DosageKind.suspension;
  if (has('bolus')) return DosageKind.bolus;
  if (has('inject') || has('infusion') || has('intraspinal')) return DosageKind.injection;
  if (has('tablet')) return DosageKind.tablet;
  if (has('capsule')) return DosageKind.capsule;
  if (has('spray')) return DosageKind.spray;
  if (has('ointment') || has('cream')) return DosageKind.ointment;
  if (has('powder')) return DosageKind.powder;
  if (has('solution') || has('liquid')) return DosageKind.solution;
  return DosageKind.other;
}

String dosageLabel(bool english, DosageKind kind) => switch (kind) {
  DosageKind.tablet => english ? 'Tablet' : 'ট্যাবলেট',
  DosageKind.bolus => english ? 'Bolus' : 'বোলাস',
  DosageKind.capsule => english ? 'Capsule' : 'ক্যাপসুল',
  DosageKind.syrup => english ? 'Syrup' : 'সিরাপ',
  DosageKind.suspension => english ? 'Suspension' : 'সাসপেনশন',
  DosageKind.drops => english ? 'Drops' : 'ড্রপ',
  DosageKind.injection => english ? 'Injection' : 'ইনজেকশন',
  DosageKind.powder => english ? 'Powder' : 'পাউডার',
  DosageKind.ointment => english ? 'Ointment / cream' : 'মলম / ক্রিম',
  DosageKind.spray => english ? 'Spray' : 'স্প্রে',
  DosageKind.solution => english ? 'Solution' : 'সলিউশন',
  DosageKind.other => english ? 'Other' : 'অন্যান্য',
};

/// The Bengali label for a stored dosage form as the doctor typed/saw it, kept as-is (the catalogue's
/// own wording) so "Pediatric Drops" is not rewritten to "drops".
String formDisplayLabel(String? form, {required bool english}) {
  final f = (form ?? '').trim();
  if (f.isEmpty) return '';
  return dosageLabel(english, dosageKind(f));
}

/// A distinct icon per dosage form (R4), so the form is recognisable without reading the label.
IconData dosageIcon(DosageKind kind) => switch (kind) {
  DosageKind.tablet => Icons.medication,
  DosageKind.bolus => Icons.egg_alt,
  DosageKind.capsule => Icons.circle_outlined,
  DosageKind.syrup => Icons.local_drink,
  DosageKind.suspension => Icons.science_outlined,
  DosageKind.drops => Icons.water_drop_outlined,
  DosageKind.injection => Icons.vaccines,
  DosageKind.powder => Icons.grain,
  DosageKind.ointment => Icons.healing_outlined,
  DosageKind.spray => Icons.air,
  DosageKind.solution => Icons.opacity,
  DosageKind.other => Icons.help_outline,
};

/// The dosage-form chip colours, shared by the printed sheet and the in-app card so a tablet reads the
/// same colour on paper and on the phone. Each pair is a light fill with its own dark text; the pairs
/// differ in hue and the label always names the form, so colour is never the only signal.
({Color bg, Color fg}) dosageChipColors(DosageKind kind) => switch (kind) {
  DosageKind.drops => (bg: const Color(0xFFDBEAFE), fg: const Color(0xFF17457F)),
  DosageKind.suspension => (bg: const Color(0xFFFDE7C7), fg: const Color(0xFF7A4100)),
  DosageKind.powder => (bg: const Color(0xFFE3F4D9), fg: const Color(0xFF2F5D12)),
  DosageKind.tablet => (bg: const Color(0xFFE0E7FF), fg: const Color(0xFF3730A3)),
  DosageKind.bolus => (bg: const Color(0xFFFCE7F3), fg: const Color(0xFF9D174D)),
  DosageKind.capsule => (bg: const Color(0xFFFEF3C7), fg: const Color(0xFF92400E)),
  DosageKind.syrup => (bg: const Color(0xFFCFFAFE), fg: const Color(0xFF155E75)),
  DosageKind.injection => (bg: const Color(0xFFEDE9FE), fg: const Color(0xFF5B21B6)),
  DosageKind.ointment => (bg: const Color(0xFFFFE4E6), fg: const Color(0xFF9F1239)),
  DosageKind.spray => (bg: const Color(0xFFDCFCE7), fg: const Color(0xFF166534)),
  DosageKind.solution => (bg: const Color(0xFFE0F2FE), fg: const Color(0xFF075985)),
  DosageKind.other => (bg: const Color(0xFFEEF1F4), fg: const Color(0xFF34465C)),
};

/// The three timing slots of a medicine for the morning/noon/night display (R3).
({int morning, int noon, int night}) medicineSlots(Map med) => (
  morning: (med['morning'] as num?)?.toInt() ?? 0,
  noon: (med['noon'] as num?)?.toInt() ?? 0,
  night: (med['night'] as num?)?.toInt() ?? 0,
);

/// "১+০+১" for morning/noon/night, or '' when none is set. In English digits when the app is English.
String timingPlus(Map med, {required bool english}) {
  final s = medicineSlots(med);
  if (s.morning + s.noon + s.night == 0) return '';
  String d(int x) => english ? '$x' : _fmtNum(x, false);
  return '${d(s.morning)}+${d(s.noon)}+${d(s.night)}';
}

/// The timing in words: "সকাল ও রাতে" / "morning and night". Empty when nothing is set.
String timingWords(Map med, {required bool english}) {
  final s = medicineSlots(med);
  final on = <String>[
    if (s.morning > 0) english ? 'morning' : 'সকাল',
    if (s.noon > 0) english ? 'noon' : 'দুপুর',
    if (s.night > 0) english ? 'night' : 'রাত',
  ];
  if (on.isEmpty) return '';
  if (on.length == 1) return on.first;
  final last = on.removeLast();
  return '${on.join(', ')} ${english ? 'and' : 'ও'} $last';
}

double cToF(num celsius) => celsius * 9 / 5 + 32;

/// One decimal, with a trailing ".0" trimmed: 104 °F stays 104 and 105.6 stays 105.6.
String formatTemperature(num celsius, {required bool english}) {
  double round(double value) => double.parse(value.toStringAsFixed(1));
  String trim(double value) => value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1);
  final c = round(celsius.toDouble()), f = round(cToF(celsius));
  return english ? '${trim(c)} °C · ${trim(f)} °F' : '${_fmtNum(trim(c), false)} °সে · ${_fmtNum(trim(f), false)} °ফা';
}

/// The vitals as printable lines: "তাপমাত্রা: ৪০.৯ °সে · ১০৫.৬ °ফা (বেশি)". Temperature is printed in
/// both units because the owner's own thermometer is usually Fahrenheit.
List<String> vitalLines(bool english, Map vitals) {
  final out = <String>[];
  for (final key in _vitalOrder) {
    final value = vitals[key];
    if (value == null) continue;
    final status = vitals['${key}Status']?.toString() ?? '';
    final suffix = status.isEmpty ? '' : ' (${statusLabel(english, key, status)})';
    final body = key == 'temperatureC'
        ? formatTemperature(value is num ? value : num.tryParse(value.toString()) ?? 0, english: english)
        : '${_fmtNum(value, english)} ${_vitalUnit(english, key)}';
    out.add('${_vitalLabel(english, key)}: $body$suffix');
  }
  return out;
}

/// The HTTP status an app exception carries, if any. Both apps have one under a different name.
Object? careErrorStatus(Object error) {
  try {
    return (error as dynamic).statusCode;
  } catch (_) {}
  try {
    return (error as dynamic).status;
  } catch (_) {}
  return null;
}

/// Whether the request never reached the server.
///
/// A response-less failure and a server refusal need different words: "no connection, retry when you
/// are back online" is actionable, "the server said no" is a different problem entirely. Both apps
/// leave the status empty when there was no response at all.
bool careOffline(Object error) {
  final status = careErrorStatus(error);
  if (status is int && status > 0) return false;
  final text = error.toString().toLowerCase();
  return text.contains('connection') ||
      text.contains('timeout') ||
      text.contains('timed out') ||
      text.contains('socket') ||
      text.contains('network') ||
      text.contains('host');
}

/// One action in the shared bottom bar: a label, what it does, and whether it is the primary (filled)
/// button.
class CareAction {
  const CareAction({required this.label, required this.onPressed, this.primary = false});
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
}

/// The single bottom action bar used across the questionnaire answers, the prescription steps and the
/// prescription view (R5): equal-height 52 dp buttons, balanced widths, labels that wrap to two lines
/// instead of clipping, so no two screens disagree about what a primary action looks like.
class CareBottomBar extends StatelessWidget {
  const CareBottomBar({super.key, required this.actions});
  final List<CareAction> actions;
  @override
  Widget build(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.all(TelemedTokens.spaceLG),
    child: Row(children: [
      for (var i = 0; i < actions.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: SizedBox(height: 52, child: actions[i].primary
          ? FilledButton(onPressed: actions[i].onPressed, child: _label(actions[i].label))
          : OutlinedButton(onPressed: actions[i].onPressed, child: _label(actions[i].label)))),
      ],
    ]),
  );
  Widget _label(String text) => Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis);
}

/// The medicine card of the prescription design (design-handoff/prescription-design-2026-12-23/
/// prescription-app-C): 1 px #CFE4E1 border at 14 radius and 14 padding, 8 between the rows, a 17 px
/// bold "১. name [strength]" with the day count on the right, a 12 px generic line, the dosage-form
/// chip, the dose line and a three-cell morning/noon/night ledger of 58 dp boxes.
const Color _medCardBorder = Color(0xFFCFE4E1);
const Color _medCardMuted = Color(0xFF465956);
const Color _medSlotOffBorder = Color(0xFF9AA6A3);
const Color _medSlotOffText = Color(0xFF55625F);

/// One medicine, drawn once for the doctor's step and for the owner's view so the two never drift.
class _MedicineCard extends StatelessWidget {
  const _MedicineCard({
    required this.english,
    required this.digits,
    required this.routeText,
    required this.med,
    required this.index,
    this.actions,
    this.footer,
  });

  final bool english;
  final String Function(Object) digits;
  final String Function(Object?) routeText;
  final Map med;
  final int index;

  /// Edit and remove, on the doctor's step only.
  final Widget? actions;

  /// Catalogue warnings (withdrawal period, prescription required) on the owner's view only.
  final Widget? footer;

  String t(String bn, String en) => english ? en : bn;

  @override
  Widget build(BuildContext context) {
    final theme = TelemedTheme.of(context);
    final s = theme.colorScheme;
    final name = '${med['name'] ?? ''}'.trim();
    final strength = '${med['strength'] ?? ''}'.trim();
    final generic = '${med['generic'] ?? ''}'.trim();
    final form = '${med['form'] ?? ''}'.trim();
    final note = '${med['note'] ?? ''}'.trim();
    final schedule = '${med['schedule'] ?? ''}'.trim();
    final days = med['durationDays'];
    final slots = medicineSlots(med);
    final plus = timingPlus(med, english: english);
    final doseLine = ['${med['dose'] ?? ''}'.trim(), routeText(med['route']), note]
        .where((text) => text.isNotEmpty)
        .join(' · ');
    final heading = (name.isEmpty ? t('ওষুধ', 'Medicine') : name) +
        (strength.isEmpty ? '' : ' [$strength]');
    final kind = dosageKind(form);
    final chip = dosageChipColors(kind);
    Widget row(Widget child) => Padding(padding: const EdgeInsets.only(top: 8), child: child);
    return Container(
      decoration: BoxDecoration(
        color: s.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _medCardBorder),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text('${digits(index + 1)}. $heading',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.3))),
          if (days != null) Padding(padding: const EdgeInsets.only(left: 8),
            child: Text(t('${digits(days)} দিন', '${digits(days)} days'),
              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3))),
        ]),
        if (generic.isNotEmpty) row(Text(generic,
          style: const TextStyle(fontSize: 12, color: _medCardMuted))),
        if (form.isNotEmpty) row(Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(color: chip.bg, borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(dosageIcon(kind), size: 11, color: chip.fg),
            const SizedBox(width: 4),
            Text(formDisplayLabel(form, english: english),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: chip.fg)),
          ]))),
        if (doseLine.isNotEmpty) row(Text(doseLine, style: const TextStyle(fontSize: 13))),
        if (plus.isNotEmpty) row(_SlotLedger(english: english, slots: slots)),
        if (schedule.isNotEmpty) row(Text(
          plus.isNotEmpty ? t('অন্য নিয়ম: $schedule', 'Other schedule: $schedule') : t('নিয়ম: $schedule', 'Schedule: $schedule'),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        if (actions != null) Padding(padding: const EdgeInsets.only(top: 4), child: actions!),
        if (footer != null) row(footer!),
      ]),
    );
  }
}

/// Morning / noon / night as three boxes of 58 dp. An unused slot is not just a paler box: it carries
/// the word "না" and a dashed border, so the ledger still reads when colour does not.
class _SlotLedger extends StatelessWidget {
  const _SlotLedger({required this.english, required this.slots});

  final bool english;
  final ({int morning, int noon, int night}) slots;

  @override
  Widget build(BuildContext context) {
    final cells = <({String label, IconData icon, int count})>[
      (label: english ? 'Morning' : 'সকাল', icon: Icons.wb_sunny_outlined, count: slots.morning),
      (label: english ? 'Noon' : 'দুপুর', icon: Icons.light_mode_outlined, count: slots.noon),
      (label: english ? 'Night' : 'রাত', icon: Icons.dark_mode_outlined, count: slots.night),
    ];
    return Row(children: [
      for (var i = 0; i < cells.length; i++) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(child: _cell(cells[i].label, cells[i].icon, cells[i].count > 0)),
      ],
    ]);
  }

  Widget _cell(String label, IconData icon, bool on) {
    final fg = on ? TelemedTokens.onPrimary : _medSlotOffText;
    final body = Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      Icon(icon, size: 22, color: fg),
      const SizedBox(height: 4),
      Text(on ? label : '$label · ${english ? 'no' : 'না'}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
    ]);
    return Container(
      height: 58,
      decoration: BoxDecoration(
        color: on ? TelemedTokens.primary : TelemedTokens.surfaceContainer,
        borderRadius: BorderRadius.circular(TelemedTokens.radiusControl),
        border: on ? Border.all(color: TelemedTokens.primary, width: 2) : null,
      ),
      child: on
          ? body
          : CustomPaint(
              foregroundPainter: const _DashedBorder(
                color: _medSlotOffBorder, radius: TelemedTokens.radiusControl, width: 2),
              child: body,
            ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius, this.width = 2});

  final Color color;
  final double radius;
  final double width;
  static const double _dash = 4;
  static const double _gap = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)));
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = color;
    for (final metric in path.computeMetrics()) {
      var start = 0.0;
      while (start < metric.length) {
        canvas.drawPath(metric.extractPath(start, (start + _dash).clamp(0, metric.length)), paint);
        start += _dash + _gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius || oldDelegate.width != width;
}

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
  List<String> diagnoses(Map data, String key) =>
    (section(data, 'diagnosis')[key] as List? ?? []).map((x) => x.toString()).toList();
  Future<void> exportPdf(CareJson rx) async {
    if (exporting) return;
    setState(() => exporting = true);
    try {
      final bytes = await buildPrescriptionPdf(rx: rx, english: widget.english);
      await FilePicker.platform.saveFile(fileName: 'prescription-${rx['serial'] ?? widget.id}.pdf',
        type: FileType.custom, allowedExtensions: ['pdf'], bytes: bytes);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('PDF সংরক্ষণ করা যায়নি।', 'Could not save PDF.'))));
    } finally { if (mounted) setState(() => exporting = false); }
  }

  @override
  Widget build(BuildContext context) => TelemedTheme(
    child: Builder(builder: _buildTelemedContent),
  );

  String digits(Object? value) => widget.english
      ? '${value ?? ''}'
      : '${value ?? ''}'.replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
  String _route(Object? route) => switch ('${route ?? ''}') {
    'IM' => t('পেশিতে', 'IM'),
    'IV' => t('শিরায়', 'IV'),
    'PO' => t('মুখে', 'Oral'),
    final other => other,
  };
  Widget _noteChip(String label) {
    final s = TelemedTheme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: s.outlineVariant),
        color: s.surfaceContainerHighest),
      child: Text(label, style: const TextStyle(fontSize: 12)));
  }
  /// One medicine as the owner reads it: the design-C card, with the catalogue's warnings underneath.
  Widget _viewMedicineCard(CareJson rx, Map med, int index) {
    final details = section(rx, '_details')[med['catalogMedicineId']];
    final warnings = <Widget>[
      if (details is Map && details['prescriptionRequired'] == true)
        _noteChip(t('প্রেস্ক্রিপশন প্রয়োজন', 'Prescription required')),
      if (details is Map)
        for (final (key, label) in [('withdrawalMilkDays', t('দুধ বন্ধ', 'Milk withdrawal')),
          ('withdrawalMeatDays', t('মাংস বন্ধ', 'Meat withdrawal'))])
          if (details[key] != null) _noteChip('$label: ${digits(details[key])} ${t('দিন', 'days')}'),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _MedicineCard(
        english: widget.english,
        digits: digits,
        routeText: _route,
        med: med,
        index: index,
        footer: warnings.isEmpty ? null : Wrap(spacing: 6, runSpacing: 6, children: warnings),
      ),
    );
  }
  Widget _buildTelemedContent(BuildContext context) {
    final s = TelemedTheme.of(context).colorScheme;
    return FutureBuilder<CareJson>(future: future, builder: (context, snap) {
      final rx = snap.data;
      final data = rx == null ? <String, dynamic>{} : section(rx, 'data');
      final patient = section(data, 'patient'), vitals = section(data, 'vitals');
      Widget card(Widget child) => Card(margin: EdgeInsets.zero, color: s.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(TelemedTokens.radiusCard), side: BorderSide(color: s.outlineVariant)),
        child: Padding(padding: const EdgeInsets.all(14), child: child));
      Widget heading(String text) => Padding(padding: const EdgeInsets.only(top: 14, bottom: 8),
        child: Text(text, style: TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)));
      final fields = [
        (t('প্রাণী', 'Animal'), [patient['animalName'], patient['species']].whereType<Object>().join(' · ')),
        (t('জাত', 'Breed'), patient['breed']?.toString() ?? '—'),
        (t('বয়স', 'Age'), patient['ageText']?.toString() ?? '—'),
        (t('লিঙ্গ', 'Sex'), patient['sex'] == null ? '—' : sexLabel(widget.english, patient['sex'])),
      ];
      final meds = medicines(data);
      final followDays = rx?['followUpDays'];
      final advice = '${data['advice'] ?? ''}'.trim();
      final doctorName = '${rx?['doctorName'] ?? ''}'.trim();
      final doctorId = '${rx?['doctorPublicId'] ?? ''}'.trim();
      final verifyToken = '${rx?['verifyToken'] ?? ''}'.trim();
      return Scaffold(
        appBar: AppBar(centerTitle: false, leading: BackButton(onPressed: () => Navigator.maybePop(context)),
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(t('প্রেস্ক্রিপশন', 'Prescription')),
            if (rx != null) Text(t('সংস্করণ ${digits(rx['version'])} · সর্বশেষ', 'Version ${digits(rx['version'])} · Latest'),
              style: TelemedTheme.of(context).textTheme.labelSmall),
          ]), actions: [if (rx != null) IconButton(tooltip: 'PDF', onPressed: exporting ? null : () => exportPdf(rx),
            icon: const Icon(Icons.download_outlined))]),
        body: snap.connectionState != ConnectionState.done ? const Center(child: CircularProgressIndicator()) :
          snap.hasError || rx == null ? Center(child: TextButton(onPressed: () => setState(() => future = load()),
            child: Text(t('আবার চেষ্টা করুন', 'Retry')))) :
          ListView(padding: const EdgeInsets.all(TelemedTokens.spaceLG), children: [
            Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(TelemedTokens.radiusCard),
              gradient: const LinearGradient(colors: [Color(0xFF0F766E), Color(0xFF0F5E58)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('প্রেস্ক্রিপশন সিরিয়াল', 'Prescription serial'),
                    style: TextStyle(fontSize: 11, color: s.onPrimary.withValues(alpha: 0.86))),
                  Text('${rx['serial'] ?? '—'}',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: s.onPrimary, letterSpacing: 0.5)),
                  if (doctorName.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
                    child: Text(doctorName,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: s.onPrimary))),
                  if (doctorId.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2),
                    child: Text('${t('ডাক্তার আইডি', 'Doctor ID')}: $doctorId',
                      style: TextStyle(fontSize: 11, color: s.onPrimary.withValues(alpha: 0.86)))),
                ])),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(rx['submittedAt']?.toString().split('T').first ?? '', style: TextStyle(fontSize: 12, color: s.onPrimary)),
                  const SizedBox(height: 4),
                  Text(t('সংস্করণ ${digits(rx['version'])}', 'Version ${digits(rx['version'])}'),
                    style: TextStyle(fontSize: 12, color: s.onPrimary.withValues(alpha: 0.9))),
                  // The same code the sheet carries (R10), so the owner can show the screen instead of
                  // the paper. Without a token there is nothing to encode and the serial stands alone.
                  if (verifyToken.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8),
                    child: Container(padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                      child: PrescriptionQr(
                        data: prescriptionQrPayload(verifyToken),
                        size: 64,
                        semanticLabel: t('প্রেস্ক্রিপশন যাচাইয়ের কিউআর কোড', 'Prescription verification QR code'),
                      ))),
                ]),
              ])),
            const SizedBox(height: 10),
            card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('রোগী ও মালিকের তথ্য', 'Patient and owner'),
                style: TelemedTheme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, c) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (label, value) in fields) SizedBox(width: c.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(14) > 18
                  ? c.maxWidth : (c.maxWidth - 8) / 2, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: TelemedTheme.of(context).textTheme.labelSmall),
                    Container(width: double.infinity, padding: const EdgeInsets.all(10), decoration: BoxDecoration(
                      border: Border.all(color: s.outlineVariant), borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)), child: Text(value)),
                  ])),
              ])),
            ])),
            if (vitalLines(widget.english, vitals).isNotEmpty) ...[
              heading(t('শারীরিক পরীক্ষা', 'Physical examination')),
              card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final line in vitalLines(widget.english, vitals))
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(line)),
              ])),
            ],
            heading(t('রোগ নির্ণয়', 'Diagnosis')),
            card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('সন্দেহজনক: ', 'Tentative: ') + (diagnoses(data, 'tentative').join(', ').isEmpty ? '—' : diagnoses(data, 'tentative').join(', '))),
              Text(t('নিশ্চিত: ', 'Confirmed: ') + (diagnoses(data, 'confirmed').join(', ').isEmpty ? '—' : diagnoses(data, 'confirmed').join(', '))),
            ])),
            heading(t('আপনার ওষুধ', 'Your medicines')),
            if (meds.isEmpty) card(Text(t('কোনো ওষুধ লেখা হয়নি।', 'No medicine was prescribed.')))
            else for (var i = 0; i < meds.length; i++) _viewMedicineCard(rx, meds[i], i),
            if (advice.isNotEmpty) ...[
              heading(t('পরামর্শ', 'Advice')),
              card(Text(advice)),
            ],
            if (followDays != null) ...[
              heading(t('ফলো-আপ', 'Follow-up')),
              card(Text(t('${digits(followDays)} দিন পর আবার জানান।', 'Follow up after ${digits(followDays)} days.'))),
            ],
          ]),
        bottomNavigationBar: rx == null ? null : CareBottomBar(actions: [
          CareAction(label: 'PDF', onPressed: exporting ? null : () => exportPdf(rx)),
          if (widget.onContactDoctor != null)
            CareAction(label: t('ডাক্তারকে জানান', 'Contact doctor'), onPressed: widget.onContactDoctor, primary: true),
        ]));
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
  /// Species and breeds from the live animal catalog, plus the pet-bird types the add-animal flow
  /// offers (pet birds have no AnimalBreed rows).
  List<CareJson> catalogSpecies = [];
  List<CareJson> birdSpecies = [];
  int? followUpDays;
  int chatWindowHours = 24;
  /// Per-field rejection reasons from this device or the API, keyed by dotted path
  /// ("vitals.temperatureC"). Marking the actual field is the point: four steps of form plus a
  /// snackbar that only says "could not save" leaves the doctor hunting for the mistake.
  Map<String, String> fieldErrors = {};
  /// The doctor types temperature in Fahrenheit by default — that is the thermometer in most clinics
  /// here. The stored value is always Celsius, because that is the unit the record is kept in.
  bool tempInF = true;
  /// A disagreement between the stored patient profile and the questionnaire answer, kept so the
  /// doctor chooses instead of one value silently winning (R7). Null when there is no conflict.
  ({String profile, String answers})? sexConflict;
  ({String profile, String answers})? ageConflict;
  String? pendingProfileSex, pendingAnswerSex, pendingProfileAge, pendingAnswerAge;
  String t(String bn, String en) => widget.english ? en : bn;
  String get base => '/api/telemed/service/${widget.consultationId}';
  @override
  void initState() { super.initState(); if (widget.fromAnswers) step = -1; load(); }
  @override
  void dispose() { saveTimer?.cancel(); super.dispose(); }

  Future<void> load() async {
    setState(() { loading = true; failed = false; });
    try {
      final draft = await widget.request('GET', '$base/prescription-draft');
      final s = await widget.request('GET', '$base/patient-summary');
      try { terms = await widget.request('GET', '/api/telemed/clinical-terms'); } catch (_) {}
      try {
        final catalog = await widget.request('GET', '/api/telemed/animal-catalog');
        catalogSpecies = (catalog['species'] as List? ?? []).whereType<Map>().map(CareJson.from).toList();
        birdSpecies = (catalog['birdSpecies'] as List? ?? []).whereType<Map>().map(CareJson.from).toList();
      } catch (_) {
        // The catalog only feeds the pickers: without it the doctor can still type the species.
      }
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
        // Sex and age come from two places — the stored animal profile and the questionnaire answer —
        // and they can disagree (the owner edits the profile, the doctor answers a form). Neither may
        // win silently: when they conflict, both are shown and the doctor chooses (R7).
        final profileSex = normalizeSex(animal['sex']);
        final answerSex = normalizeSex(answers['g_sex'] ?? answers['sex']);
        pendingProfileSex = profileSex;
        pendingAnswerSex = answerSex;
        final savedSex = normalizeSex(patient['sex']);
        sexConflict = profileSex != null && answerSex != null && profileSex != answerSex && savedSex == null
          ? (profile: profileSex, answers: answerSex) : null;
        if (savedSex != null) { patient['sex'] = savedSex; }
        else if (sexConflict == null) { patient.putIfAbsent('sex', () => profileSex ?? answerSex ?? 'UNKNOWN'); }
        else { patient.remove('sex'); }

        // Questionnaire age (g_age) is stored in months; profile age is derived from date of birth.
        final dob = DateTime.tryParse(animal['dateOfBirth']?.toString() ?? '');
        final profileMonths = dob == null ? null : (DateTime.now().difference(dob).inDays / 30.4375).round();
        final rawAnswerAge = num.tryParse(answers['g_age']?.toString() ?? '');
        pendingProfileAge = profileMonths == null ? null : ageMonthsLabel(profileMonths, english: widget.english);
        pendingAnswerAge = rawAnswerAge == null ? null : ageMonthsLabel(rawAnswerAge.round(), english: widget.english);
        final savedAge = patient['ageText']?.toString().trim() ?? '';
        final ageDisagrees = profileMonths != null && rawAnswerAge != null && (profileMonths - rawAnswerAge.round()).abs() > 1;
        ageConflict = ageDisagrees && savedAge.isEmpty ? (profile: pendingProfileAge!, answers: pendingAnswerAge!) : null;
        if (savedAge.isNotEmpty) { /* keep the doctor's saved value */ }
        else if (ageConflict == null) {
          patient.putIfAbsent('ageText', () => pendingAnswerAge ?? pendingProfileAge ?? (answers['age']?.toString() ?? ''));
        } else { patient.remove('ageText'); }
        final weight = num.tryParse(animal['weightKg']?.toString() ?? '');
        if (weight != null) vitals.putIfAbsent('weightKg', () => weight);
        // A farm tag is a separate identifier from the animal's name; the field only appears when the
        // patient record actually has one.
        final tag = animal['tagNumber']?.toString().trim() ?? '';
        if (tag.isNotEmpty) patient.putIfAbsent('tagNumber', () => tag);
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
  /// What the API accepts for each vital, checked here first so one mistyped optional number cannot
  /// block the whole draft. The offending value is dropped from the payload and its field marked;
  /// everything else still saves, and the doctor can advance and fix it in place.
  Map<String, String> checkVitals(Map<String, dynamic> snapshot) {
    final vitals = snapshot['vitals'];
    if (vitals is! Map) return const {};
    final problems = <String, String>{};
    void check(String key, num min, num max, String message) {
      final raw = vitals[key];
      if (raw == null) return;
      final value = raw is num ? raw : num.tryParse(raw.toString());
      if (value != null && value >= min && value <= max) return;
      problems['vitals.$key'] = message;
      vitals.remove(key);
    }
    check('temperatureC', 30, 45, t('তাপমাত্রা ৩০–৪৫ °সে (৮৬–১১৩ °ফা) এর মধ্যে দিন।',
      'Temperature must be between 30 and 45 °C (86 and 113 °F).'));
    check('pulse', 10, 1000, t('নাড়ি ১০ থেকে ১০০০ এর মধ্যে দিন।', 'Pulse must be between 10 and 1000 per minute.'));
    check('respiration', 2, 1000, t('শ্বাস ২ থেকে ১০০০ এর মধ্যে দিন।', 'Respiration must be between 2 and 1000 per minute.'));
    check('weightKg', 0.005, 2000, t('ওজন ০.০০৫ থেকে ২০০০ কেজির মধ্যে দিন।', 'Weight must be between 0.005 and 2000 kg.'));
    return problems;
  }
  bool get _blockedOnFirstStep => fieldErrors.keys.any((p) => p.startsWith('vitals.') || p.startsWith('patient.'));
  Future<bool> save() async {
    saveTimer?.cancel();
    Object? clean(Object? value) {
      if (value is Map) return <String, dynamic>{for (final e in value.entries)
        if (e.value != null && !(e.value is String && (e.value as String).trim().isEmpty)) e.key.toString(): clean(e.value)};
      if (value is List) return value.map(clean).toList();
      return value;
    }
    final snapshot = clean(data) as Map<String, dynamic>;
    final problems = checkVitals(snapshot);
    if (problems.isNotEmpty && mounted) {
      setState(() { fieldErrors = {...fieldErrors, ...problems}; error = problems.values.first; });
    }
    final followUp = followUpDays, window = chatWindowHours;
    saveChain = saveChain.then((_) async {
      if (mounted) setState(() => saving = true);
      try {
        await widget.request('PUT', '$base/prescription-draft', {'data': snapshot,
          if (followUp != null) 'followUpDays': followUp, 'chatWindowHours': window});
        return true;
      } catch (caught) {
        final fields = careFieldErrors(caught);
        final message = fields.isEmpty ? null : fields.first.message;
        if (mounted) setState(() {
          for (final f in fields) { fieldErrors[f.path] = f.message; }
          if (message != null) error = message;
        });
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(message ?? t('সংরক্ষণ করা যায়নি।', 'Could not save draft.'))));
        return false;
      } finally { if (mounted) setState(() => saving = false); }
    });
    return saveChain;
  }
  void changed(String key) {
    edited.add(key);
    fieldErrors.remove(key);
    if (mounted) setState(() {});
    saveTimer?.cancel();
    saveTimer = Timer(const Duration(milliseconds: 700), save);
  }
  Future<void> next() async {
    if (step == -1) { setState(() => step = 0); return; }
    if (step == 3) { await submit(); return; }
    final patient = section('patient');
    if (step == 0) {
      const labels = {'ownerName': ('মালিকের নাম আবশ্যক', 'Owner name is required'),
        'animalName': ('প্রাণীর নাম আবশ্যক', 'Animal name is required'),
        'species': ('প্রজাতি আবশ্যক', 'Species is required'),
        'ageText': ('বয়স আবশ্যক', 'Age is required')};
      final missing = [for (final key in labels.keys)
        if ((patient[key]?.toString().trim() ?? '').isEmpty) key];
      if (missing.isNotEmpty) {
        setState(() {
          for (final key in missing) { fieldErrors['patient.$key'] = t(labels[key]!.$1, labels[key]!.$2); }
          fieldVersion++;
          error = t(labels[missing.first]!.$1, labels[missing.first]!.$2);
        });
        return;
      }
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
    if (!mounted) return;
    setState(() {
      busy = false;
      if (ok) { step++; error = null; verified = false; }
      // A rejected patient or vital field lives on step 0; go there rather than leave the doctor on a
      // step whose fields are all fine.
      else if (_blockedOnFirstStep) { step = 0; fieldVersion++; }
    });
  }
  Future<void> submit() async {
    if (!verified || busy) return;
    setState(() { busy = true; error = null; });
    final ok = await save();
    if (!ok) {
      if (mounted) setState(() { busy = false; if (_blockedOnFirstStep) { step = 0; fieldVersion++; } });
      return;
    }
    try {
      final result = await widget.request('POST', '$base/prescription-submit', {
        'completeService': false, if (followUpDays != null) 'followUpDays': followUpDays, 'chatWindowHours': chatWindowHours,
      });
      if (mounted) { allowPop = true; Navigator.of(context).pop(result['id']); }
    } catch (caught) {
      final fields = careFieldErrors(caught);
      if (mounted) setState(() {
        busy = false;
        for (final f in fields) { fieldErrors[f.path] = f.message; }
        error = fields.isEmpty
            ? t('প্রেসক্রিপশন জমা দেওয়া যায়নি। তথ্য যাচাই করে আবার চেষ্টা করুন।',
                'Could not submit the prescription. Check the details and retry.')
            : fields.first.message;
        if (_blockedOnFirstStep) { step = 0; fieldVersion++; }
      });
    }
  }
  String digits(Object value) => widget.english ? value.toString() : value.toString().replaceAllMapped(
    RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);
  String latin(String value) => value.replaceAllMapped(RegExp('[০-৯]'), (m) => '০১২৩৪৫৬৭৮৯'.indexOf(m[0]!).toString());
  int fieldVersion = 0;
  String? error;
  Widget field(String group, String key, String label, {bool number = false, bool whole = false, String? source}) {
    final values = section(group), c = TelemedTheme.of(context).colorScheme;
    final value = values[key], rejection = fieldErrors['$group.$key'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
        Text(label, style: TelemedTheme.of(context).textTheme.labelSmall),
        if (source != null && value != null && value.toString().isNotEmpty && !edited.contains('$group.$key'))
          Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(
            color: c.secondaryContainer, borderRadius: BorderRadius.circular(10)),
            child: Text(source, style: TelemedTheme.of(context).textTheme.labelSmall?.copyWith(color: c.onSecondaryContainer))),
      ]),
      const SizedBox(height: 4),
      TextFormField(key: ValueKey('$group.$key.$fieldVersion'), initialValue: value == null ? '' : number ? digits(value) : value.toString(),
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        decoration: InputDecoration(isDense: true, errorText: rejection, contentPadding: const EdgeInsets.all(TelemedTokens.spaceMD),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        onChanged: (raw) {
          final text = raw.trim();
          if (text.isEmpty) { values.remove(key); } else if (number) {
            final n = num.tryParse(latin(text));
            if (n == null) { values.remove(key); } else { values[key] = whole ? n.round() : n; }
          } else { values[key] = text; }
          changed('$group.$key');
        }),
    ]);
  }
  /// The unit the doctor is typing in. The stored value stays Celsius; only the box and the toggle
  /// change, so the record and the print are always in one unit.
  double typedToCelsius(num typed) => tempInF ? (typed - 32) * 5 / 9 : typed.toDouble();
  String celsiusAsTyped(Object? celsius) {
    if (celsius is! num) return '';
    final value = tempInF ? cToF(celsius) : celsius.toDouble();
    final rounded = double.parse(value.toStringAsFixed(1));
    return digits(rounded == rounded.roundToDouble() ? rounded.toStringAsFixed(0) : rounded.toStringAsFixed(1));
  }
  Widget temperatureField() {
    final vitals = section('vitals'), c = TelemedTheme.of(context).colorScheme;
    final rejection = fieldErrors['vitals.temperatureC'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Text(t('তাপমাত্রা', 'Temperature'), style: TelemedTheme.of(context).textTheme.labelSmall),
        const SizedBox(width: 6),
        Expanded(child: Text(t('থার্মোমিটারের রিডিং অনুযায়ী', 'Enter it as the thermometer reads'),
          style: TelemedTheme.of(context).textTheme.labelSmall?.copyWith(color: c.onSurfaceVariant))),
        SegmentedButton<bool>(segments: [ButtonSegment(value: true, label: Text(t('°ফা', '°F'))),
          ButtonSegment(value: false, label: Text(t('°সে', '°C')))],
          selected: {tempInF}, showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
          onSelectionChanged: (pick) => setState(() { tempInF = pick.first; fieldVersion++; })),
      ]),
      const SizedBox(height: 4),
      TextFormField(key: ValueKey('vitals.temperatureC.$fieldVersion'),
        initialValue: celsiusAsTyped(vitals['temperatureC']),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(isDense: true, errorText: rejection, hintText: tempInF ? '104' : '40',
          suffixText: tempInF ? t('°ফা', '°F') : t('°সে', '°C'),
          contentPadding: const EdgeInsets.all(TelemedTokens.spaceMD),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        onChanged: (raw) {
          final typed = num.tryParse(latin(raw.trim()));
          if (typed == null) { vitals.remove('temperatureC'); }
          else { vitals['temperatureC'] = double.parse(typedToCelsius(typed).toStringAsFixed(1)); }
          changed('vitals.temperatureC');
        }),
    ]);
  }
  /// Three-way assessment of a measured vital. Never pre-selected: a doctor who did not judge the
  /// sign must not have an assessment recorded on his behalf.
  Widget statusChips(String vitalKey) {
    final vitals = section('vitals');
    final current = vitals['${vitalKey}Status']?.toString();
    return Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 6, runSpacing: 6, children: [
      for (final status in ['LOW', 'NORMAL', 'HIGH'])
        ChoiceChip(label: Text(statusLabel(widget.english, vitalKey, status)), selected: current == status,
          visualDensity: VisualDensity.compact,
          onSelected: (pick) => setState(() {
            if (pick) { vitals['${vitalKey}Status'] = status; } else { vitals.remove('${vitalKey}Status'); }
            changed('vitals.${vitalKey}Status');
          })),
    ]));
  }
  /// A vital with its assessment under it, full width, so three Bengali chips fit a 320 dp screen.
  Widget vitalBlock(String key, Widget input) => Padding(padding: const EdgeInsets.only(bottom: 12),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [input, statusChips(key)]));
  /// A read-only field that opens a catalog picker. Species and breed are picked, not typed: a typed
  /// species cannot be matched to a question group, and a breed that does not belong to the chosen
  /// species is a wrong record.
  Widget selectorField(String key, String label, String value, String hint, VoidCallback onTap, {String? source}) {
    final c = TelemedTheme.of(context).colorScheme;
    final rejection = fieldErrors['patient.$key'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
        Text(label, style: TelemedTheme.of(context).textTheme.labelSmall),
        if (source != null && value.isNotEmpty && !edited.contains('patient.$key'))
          Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(
            color: c.secondaryContainer, borderRadius: BorderRadius.circular(10)),
            child: Text(source, style: TelemedTheme.of(context).textTheme.labelSmall?.copyWith(color: c.onSecondaryContainer))),
      ]),
      const SizedBox(height: 4),
      InkWell(onTap: onTap, borderRadius: BorderRadius.circular(10), child: InputDecorator(
        isEmpty: value.isEmpty,
        decoration: InputDecoration(isDense: true, errorText: rejection,
          contentPadding: const EdgeInsets.all(TelemedTokens.spaceMD), suffixIcon: const Icon(Icons.expand_more, size: 20),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        child: Text(value.isEmpty ? hint : value, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: value.isEmpty ? TextStyle(color: c.onSurfaceVariant) : null))),
    ]);
  }
  Map? catalogEntry(String code) {
    final wanted = code.trim().toUpperCase();
    for (final s in catalogSpecies) {
      if ((s['code']?.toString().toUpperCase() ?? '') == wanted) return s;
    }
    return null;
  }
  Future<({String label, String? code})?> pickFrom(String title, List<({String label, String code})> items,
      {String? currentCode, String? hint}) => showDialog<({String label, String? code})>(context: context,
    builder: (_) => _CatalogPicker(english: widget.english, title: title, items: items, currentCode: currentCode, hint: hint));
  Future<void> pickSpecies() async {
    final patient = section('patient');
    final rows = <({String label, String code})>[
      for (final s in catalogSpecies) (label: s['label']?.toString() ?? '', code: s['code']?.toString() ?? ''),
    ].where((r) => r.label.isNotEmpty && r.code.isNotEmpty).toList();
    if (rows.isEmpty) {
      // No catalog reachable: typing it is worse than picking, but better than a dead field.
      await editPrefill('patient', 'species', t('প্রজাতি', 'Species'), false);
      return;
    }
    final picked = await pickFrom(t('প্রজাতি বাছুন', 'Choose species'), rows,
      currentCode: patient['speciesCode']?.toString(), hint: t('প্রজাতি খুঁজুন', 'Search species'));
    if (picked == null || !mounted) return;
    setState(() {
      patient['species'] = picked.label;
      if (picked.code == null) { patient.remove('speciesCode'); } else { patient['speciesCode'] = picked.code; }
      // A breed belongs to exactly one species; keeping the old one would file a cow's breed under a dog.
      patient.remove('breed');
      patient.remove('breedCode');
      edited.remove('patient.breed');
      changed('patient.species');
    });
  }
  Future<void> pickBreed() async {
    final patient = section('patient');
    final speciesCode = patient['speciesCode']?.toString().toUpperCase() ?? '';
    final species = catalogEntry(speciesCode);
    final rows = <({String label, String code})>[
      // Pet birds have no AnimalBreed rows; the add-animal flow offers the named bird species instead.
      if (speciesCode == 'PET_BIRD')
        for (final b in birdSpecies) (label: b['label']?.toString() ?? '', code: b['code']?.toString() ?? ''),
      if (species != null)
        for (final b in (species['breeds'] as List? ?? []).whereType<Map>())
          (label: b['label']?.toString() ?? '', code: b['code']?.toString() ?? ''),
    ].where((r) => r.label.isNotEmpty).toList();
    if (rows.isEmpty) {
      await editPrefill('patient', 'breed', t('জাত', 'Breed'), false);
      return;
    }
    final picked = await pickFrom(t('জাত বাছুন', 'Choose breed'), rows,
      currentCode: patient['breedCode']?.toString(), hint: t('জাত খুঁজুন', 'Search breed'));
    if (picked == null || !mounted) return;
    setState(() {
      patient['breed'] = picked.label;
      if (picked.code == null) { patient.remove('breedCode'); } else { patient['breedCode'] = picked.code; }
      changed('patient.breed');
    });
  }
  void chooseSex(String code) {
    section('patient')['sex'] = code;
    sexConflict = null;
    changed('patient.sex');
  }
  void chooseAge(String text) {
    section('patient')['ageText'] = text;
    ageConflict = null;
    changed('patient.ageText');
  }
  /// Both candidate values, shown together so the doctor picks; the buttons carry the source so it is
  /// obvious which record each value came from.
  Widget _conflictCard(String title, String profileLabel, String answersLabel,
      VoidCallback onProfile, VoidCallback onAnswers) {
    final c = TelemedTheme.of(context).colorScheme;
    return Container(padding: const EdgeInsets.all(TelemedTokens.spaceMD), decoration: BoxDecoration(
      color: c.errorContainer, borderRadius: BorderRadius.circular(TelemedTokens.radiusControl)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.warning_amber_rounded, size: 18, color: c.onErrorContainer), const SizedBox(width: 6),
          Expanded(child: Text(title, style: TextStyle(color: c.onErrorContainer, fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: c.onErrorContainer, side: BorderSide(color: c.onErrorContainer)),
            onPressed: onProfile, child: Text(profileLabel)),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: c.onErrorContainer, side: BorderSide(color: c.onErrorContainer)),
            onPressed: onAnswers, child: Text(answersLabel)),
        ]),
      ]));
  }
  Widget sexField() {
    final patient = section('patient');
    final conflict = sexConflict;
    final value = normalizeSex(patient['sex']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (conflict != null) ...[
        _conflictCard(
          t('প্রোফাইল ও প্রশ্নপত্রের লিঙ্গ মিলছে না — একটি বেছে নিন।',
            'Profile and questionnaire sex disagree — choose one.'),
          t('প্রোফাইল: ${sexLabel(false, conflict.profile)}', 'Profile: ${sexLabel(true, conflict.profile)}'),
          t('প্রশ্নপত্র: ${sexLabel(false, conflict.answers)}', 'Questionnaire: ${sexLabel(true, conflict.answers)}'),
          () => chooseSex(conflict.profile), () => chooseSex(conflict.answers)),
        const SizedBox(height: 10),
      ],
      Text(t('লিঙ্গ', 'Sex'), style: TelemedTheme.of(context).textTheme.labelSmall),
      const SizedBox(height: 4),
      DropdownButtonFormField<String>(key: ValueKey('patient.sex.${value ?? 'null'}'),
        initialValue: value, isExpanded: true,
        hint: Text(t('লিঙ্গ বাছুন', 'Pick sex')),
        decoration: InputDecoration(isDense: true, errorText: fieldErrors['patient.sex'],
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
        items: [for (final (v, bn, en) in [('MALE','পুরুষ','Male'),('FEMALE','স্ত্রী','Female'),('UNKNOWN','অজানা','Unknown')])
          DropdownMenuItem(value: v, child: Text(t(bn, en), overflow: TextOverflow.ellipsis))],
        onChanged: (v) { if (v != null) { section('patient')['sex'] = v; changed('patient.sex'); } }),
    ]);
  }
  /// The age field with its own profile-vs-questionnaire chooser above it.
  Widget ageField() {
    final conflict = ageConflict;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (conflict != null) ...[
        _conflictCard(
          t('প্রোফাইল ও প্রশ্নপত্রের বয়স মিলছে না — একটি বেছে নিন।',
            'Profile and questionnaire age disagree — choose one.'),
          t('প্রোফাইল: ${conflict.profile}', 'Profile: ${conflict.profile}'),
          t('প্রশ্নপত্র: ${conflict.answers}', 'Questionnaire: ${conflict.answers}'),
          () => chooseAge(conflict.profile), () => chooseAge(conflict.answers)),
        const SizedBox(height: 10),
      ],
      field('patient','ageText',t('বয়স','Age'), source: t('প্রোফাইল', 'Profile')),
    ]);
  }
  Widget pair(Widget a, Widget b) => Padding(padding: const EdgeInsets.only(bottom: 12), child: Row(
    crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]));
  Future<void> editPrefill(String group, String key, String label, bool numeric) async {
    if (group == 'history') { await editHistory(); return; }
    if (group == 'patient' && key == 'breed') { await editSpeciesBreed(); return; }
    final values = section(group);
    final isTemperature = group == 'vitals' && key == 'temperatureC';
    final unit = tempInF ? t('°ফা', '°F') : t('°সে', '°C');
    String value = isTemperature ? celsiusAsTyped(values[key]) : values[key]?.toString() ?? '';
    final result = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(isTemperature ? '$label ($unit)' : label), content: TextFormField(initialValue: value,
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
    if (result.trim().isEmpty) { values.remove(key); }
    else { values[key] = isTemperature && parsed != null ? double.parse(typedToCelsius(parsed).toStringAsFixed(1)) : numeric ? parsed : result.trim(); }
    changed('$group.$key');
  }
  Future<void> editSpeciesBreed() async {
    await pickSpecies();
    if (mounted) await pickBreed();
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
      (t('তাপমাত্রা','Temperature'), vitals['temperatureC'] == null ? '' : formatTemperature(vitals['temperatureC'] as num, english: widget.english), t('তাপমাত্রা','Temperature'), 'vitals','temperatureC',true),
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
    final patient = section('patient');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t('রোগী ও প্রাণী', 'Patient and animal'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      pair(field('patient','ownerName',t('মালিক','Owner'), source: profile), field('patient','animalName',t('নাম','Name'), source: profile)),
      pair(selectorField('species', t('প্রজাতি','Species'), patient['species']?.toString() ?? '', t('প্রজাতি বাছুন','Pick species'), pickSpecies, source: profile),
        selectorField('breed', t('জাত','Breed'), patient['breed']?.toString() ?? '',
          patient['speciesCode'] == null && (patient['species']?.toString() ?? '').isEmpty ? t('আগে প্রজাতি বাছুন','Pick species first') : t('জাত বাছুন','Pick breed'),
          pickBreed, source: answers)),
      pair(sexField(), ageField()),
      // The tag is a farm identifier and exists for only some animals. Shown only when the patient
      // record has one — the field labelled "ট্যাগ" used to hold the animal's name.
      if ((patient['tagNumber']?.toString().trim() ?? '').isNotEmpty) ...[
        const SizedBox(height: 12),
        field('patient','tagNumber',t('ট্যাগ নম্বর','Tag number'), source: profile),
      ],
      const SizedBox(height: 16),
      Text(t('শারীরিক পরীক্ষা', 'Physical examination'), style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      vitalBlock('temperatureC', temperatureField()),
      vitalBlock('pulse', field('vitals','pulse',t('নাড়ি / মিনিট','Pulse / min'), number: true, whole: true)),
      vitalBlock('respiration', field('vitals','respiration',t('শ্বাস / মিনিট','Respiration / min'), number: true, whole: true)),
      field('vitals','weightKg',t('ওজন (কেজি)','Weight (kg)'), number: true, source: profile),
      const SizedBox(height: 12),
      Text(t('সবুজ ট্যাগের ঘর রোগীর তথ্য থেকে ভরা। আপনি বদলালে আর মুছবে না।',
        'Fields with a tag come from patient information. Your changes are preserved.'),
        style: TelemedTheme.of(context).textTheme.bodySmall),
      const SizedBox(height: 6),
      Text(t('তাপমাত্রা, নাড়ি ও শ্বাসের পাশে ডাক্তারের নিজের মূল্যায়ন আলাদা করে দেওয়া যায় — যন্ত্র ছাড়া রোগীকেও মূল্যায়ন করা যায়।',
        'The assessment beside each sign is the doctor’s own call, and can be recorded even without a reading.'),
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
  /// Opens the full-height medicine sheet to add a new medicine or edit an existing one. The sheet owns
  /// its own text fields and writes each finished medicine straight into the medicines model, so the
  /// scrolling step never holds editable state a rebuild could drop (R2), and adding another medicine is
  /// one tap from inside the same sheet (R1).
  Future<void> openMedicineSheet({Map? existing, int? index}) {
    var replaceIndex = index;
    void commit(CareJson med) {
      setState(() {
        final meds = list('medicines');
        if (replaceIndex != null && replaceIndex! >= 0 && replaceIndex! < meds.length) {
          meds[replaceIndex!] = med;
          replaceIndex = null;
        } else {
          meds.add(med);
        }
        changed('medicines');
      });
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: TelemedTheme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _MedicineSheet(
        request: widget.request,
        english: widget.english,
        initial: existing == null ? null : CareJson.from(existing),
        onSaveToList: (med) => widget.request('POST', '/api/telemed/my-medicines', med),
        onCommit: commit,
      ),
    );
  }
  void removeMedicine(int index) {
    final meds = list('medicines');
    if (index < 0 || index >= meds.length) return;
    final removed = meds.removeAt(index);
    changed('medicines');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(t('ওষুধ সরানো হয়েছে', 'Medicine removed')),
      action: SnackBarAction(label: t('ফিরিয়ে আনুন', 'Undo'), onPressed: () {
        setState(() {
          final target = list('medicines');
          target.insert(index.clamp(0, target.length), removed);
          changed('medicines');
        });
      }),
    ));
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
  /// The doctor's copy of the medicine card: the same design-C layout the owner sees, with edit and
  /// remove underneath. Keeping the two on one widget is what stops the step and the finished sheet
  /// from disagreeing about the same medicine.
  Widget _medicineCard(Map med, int index) {
    final c = TelemedTheme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _MedicineCard(
        english: widget.english,
        digits: digits,
        routeText: routeLabel,
        med: med,
        index: index,
        actions: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton.icon(
            onPressed: () => openMedicineSheet(existing: med, index: index),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(t('সম্পাদনা', 'Edit'))),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: () => removeMedicine(index),
            style: TextButton.styleFrom(foregroundColor: c.error),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(t('সরান', 'Remove'))),
        ]),
      ),
    );
  }
  Widget medicineStep() {
    final c = TelemedTheme.of(context).colorScheme;
    final meds = list('medicines');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FilledButton.icon(
        key: const ValueKey('med-open'),
        onPressed: () => openMedicineSheet(),
        icon: const Icon(Icons.add_circle_outline),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        label: Text(t('ওষুধ খুঁজুন / যোগ করুন', 'Find / add medicine'))),
      const SizedBox(height: 10),
      if (meds.whereType<Map>().isEmpty)
        Container(width: double.infinity, padding: const EdgeInsets.all(TelemedTokens.spaceMD),
          decoration: BoxDecoration(color: c.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(TelemedTokens.radiusCard)),
          child: Text(t('এখনো কোনো ওষুধ যোগ করা হয়নি।', 'No medicine added yet.'))),
      for (final (i, med) in meds.indexed) if (med is Map) _medicineCard(med, i),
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
    final vitals = vitalLines(widget.english, v).join(' · ');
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
          CareBottomBar(actions: [
            if (step > 0) CareAction(label: t('আগের', 'Back'), onPressed: busy ? null : () => setState(() { step--; error = null; })),
            CareAction(label: step == 3 ? t('জমা দিন', 'Submit') : t('পরের ধাপ', 'Next step'),
              onPressed: busy || (step == 3 && !verified) ? null : next, primary: true),
          ]),
        ])));
  }
}

/// Searchable list over catalog rows (species, or the breeds of the chosen species).
/// "অন্যান্য (লিখুন)" is always the last row: a breed that is not in the catalog is still recorded
/// as free text, exactly as before.
class _CatalogPicker extends StatefulWidget {
  const _CatalogPicker({required this.english, required this.title, required this.items,
    this.currentCode, this.hint});
  final bool english;
  final String title;
  final List<({String label, String code})> items;
  final String? currentCode;
  final String? hint;
  @override
  State<_CatalogPicker> createState() => _CatalogPickerState();
}

class _CatalogPickerState extends State<_CatalogPicker> {
  final search = TextEditingController();
  String t(String bn, String en) => widget.english ? en : bn;

  @override
  void dispose() { search.dispose(); super.dispose(); }

  String _bn(Object value) => widget.english ? value.toString() : value.toString().replaceAllMapped(
    RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);

  Future<void> _other() async {
    String typed = '';
    final result = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
      title: Text(t('অন্যান্য (লিখুন)', 'Other (type it)')),
      content: TextField(autofocus: true, maxLength: 60, onChanged: (v) => typed = v,
        decoration: InputDecoration(hintText: t('নাম লিখুন', 'Type the name'))),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(t('বাতিল', 'Cancel'))),
        FilledButton(onPressed: () => Navigator.pop(dialog, typed.trim()), child: Text(t('ঠিক আছে', 'OK')))]));
    if (result == null || result.isEmpty || !mounted) return;
    Navigator.pop(context, (label: result, code: null));
  }

  @override
  Widget build(BuildContext context) {
    final c = TelemedTheme.of(context).colorScheme;
    final query = search.text.trim().toLowerCase();
    final visible = widget.items.where((row) => query.isEmpty || row.label.toLowerCase().contains(query)).toList();
    return TelemedTheme(child: Builder(builder: (context) => Dialog(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 16, 8, 8), child: Row(children: [
            Expanded(child: Text(widget.title, style: TelemedTheme.of(context).textTheme.titleMedium)),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close),
              tooltip: t('বাতিল', 'Cancel')),
          ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(
            controller: search, autofocus: widget.items.length > 8, onChanged: (_) => setState(() {}),
            decoration: InputDecoration(isDense: true, prefixIcon: const Icon(Icons.search, size: 20),
              hintText: widget.hint ?? t('খুঁজুন', 'Search'), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))))),
          const SizedBox(height: 8),
          Flexible(child: visible.isEmpty
            ? Padding(padding: const EdgeInsets.all(20), child: Text(t('কিছু পাওয়া যায়নি। নিচে “অন্যান্য” থেকে নিজে লিখুন।',
                'Nothing found. Type it under “Other” below.'), style: TextStyle(color: c.onSurfaceVariant)))
            : ListView.builder(shrinkWrap: true, itemCount: visible.length, itemBuilder: (_, i) {
                final row = visible[i];
                final selected = widget.currentCode != null && row.code == widget.currentCode;
                return ListTile(dense: true, title: Text(_bn(row.label)), selected: selected,
                  trailing: selected ? Icon(Icons.check, color: c.primary) : null,
                  onTap: () => Navigator.pop(context, (label: row.label, code: row.code)));
              })),
          const Divider(height: 1),
          ListTile(dense: true, leading: const Icon(Icons.edit_outlined),
            title: Text(t('অন্যান্য (লিখুন)', 'Other (type it)')), onTap: _other),
        ])),
    )));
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

/// Full-height medicine picker/editor (R1). Phase one is the autofocused search: catalogue results
/// (form icon, brand, strength, form name, generic, company), the doctor's own saved medicines, and a
/// button fixed at the bottom to add a medicine that is not listed. Phase two is the picked medicine's
/// details — route, dose, morning/noon/night (or another rule), days and note — with "add to
/// prescription" and "add and another". The doctor's own free-typed medicine can be saved to their
/// private list; it never enters the shared catalogue (R1, R4). Every finished medicine is handed to
/// [onCommit] immediately, so nothing depends on the sheet staying open or the step rebuilding (R2).
class _MedicineSheet extends StatefulWidget {
  const _MedicineSheet({required this.request, required this.english, required this.initial,
    required this.onSaveToList, required this.onCommit});
  final CareRequest request;
  final bool english;
  final CareJson? initial;
  final Future<CareJson> Function(CareJson med) onSaveToList;
  final void Function(CareJson med) onCommit;
  @override
  State<_MedicineSheet> createState() => _MedicineSheetState();
}

class _MedicineSheetState extends State<_MedicineSheet> {
  String t(String bn, String en) => widget.english ? en : bn;
  String digits(Object v) => widget.english
      ? v.toString()
      : v.toString().replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);

  late bool details;
  final search = TextEditingController();
  Timer? debounce;
  int gen = 0;
  List<CareJson> results = [];
  List<CareJson> saved = [];
  bool searching = false, failed = false;

  final nameCtrl = TextEditingController();
  final strengthCtrl = TextEditingController();
  final genericCtrl = TextEditingController();
  final companyCtrl = TextEditingController();
  final routeCtrl = TextEditingController();
  final doseCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  String? form, catalogId;
  bool morning = false, noon = false, night = false;
  String schedule = '';
  int runDays = 3;
  bool saveToList = false;
  String? error;

  @override
  void initState() {
    super.initState();
    details = widget.initial != null;
    if (widget.initial != null) _loadInitial(widget.initial!);
    _loadSaved();
  }
  @override
  void dispose() {
    debounce?.cancel();
    for (final c in [search, nameCtrl, strengthCtrl, genericCtrl, companyCtrl, routeCtrl, doseCtrl, noteCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _loadInitial(CareJson m) {
    nameCtrl.text = m['name']?.toString() ?? '';
    strengthCtrl.text = m['strength']?.toString() ?? '';
    genericCtrl.text = m['generic']?.toString() ?? '';
    companyCtrl.text = m['company']?.toString() ?? '';
    routeCtrl.text = m['route']?.toString() ?? '';
    doseCtrl.text = m['dose']?.toString() ?? '';
    noteCtrl.text = m['note']?.toString() ?? '';
    form = m['form']?.toString();
    catalogId = m['catalogMedicineId']?.toString();
    runDays = (m['durationDays'] as num?)?.toInt() ?? 3;
    final plus = timingPlus(m, english: true);
    if (plus.isNotEmpty) {
      final parts = plus.split('+');
      morning = parts.length > 0 && parts[0] != '0';
      noon = parts.length > 1 && parts[1] != '0';
      night = parts.length > 2 && parts[2] != '0';
      schedule = '';
    } else {
      // A legacy free-text frequency ("2", "প্রতিদিন") becomes "another rule" text so it is never lost.
      schedule = (m['schedule']?.toString().isNotEmpty ?? false) ? m['schedule'].toString() : (m['frequency']?.toString() ?? '');
    }
  }

  Future<void> _loadSaved() async {
    try {
      final res = await widget.request('GET', '/api/telemed/my-medicines');
      if (!mounted) return;
      setState(() => saved = (res['items'] as List? ?? []).whereType<Map>().map(CareJson.from).toList());
    } catch (_) {}
  }

  void _onSearch(String q) {
    debounce?.cancel();
    final mine = ++gen;
    final query = q.trim();
    if (query.length < 2) { setState(() { results = []; failed = false; searching = false; }); return; }
    setState(() => searching = true);
    debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final response = await widget.request('GET', '/api/telemed/medicine-search?q=${Uri.encodeQueryComponent(query)}');
        if (!mounted || mine != gen) return;
        setState(() { results = (response['items'] as List? ?? []).whereType<Map>().map(CareJson.from).toList(); failed = false; searching = false; });
      } catch (_) {
        if (!mounted || mine != gen) return;
        setState(() { results = []; failed = true; searching = false; });
      }
    });
  }

  void _select(CareJson r) {
    nameCtrl.text = r['name']?.toString() ?? '';
    form = r['form']?.toString();
    final strengths = (r['strengths'] as List? ?? const []).whereType<String>().toList();
    strengthCtrl.text = strengths.isEmpty ? '' : strengths.first;
    genericCtrl.text = r['generic']?.toString() ?? '';
    companyCtrl.text = r['manufacturer']?.toString() ?? '';
    catalogId = r['id']?.toString();
    final last = r['lastUsed'];
    if (last is Map) {
      if ((last['dose']?.toString() ?? '').isNotEmpty) doseCtrl.text = last['dose'].toString();
      if ((last['route']?.toString() ?? '').isNotEmpty) routeCtrl.text = last['route'].toString();
      final d = (last['durationDays'] as num?)?.toInt();
      if (d != null && d >= 1 && d <= 365) runDays = d;
    }
    setState(() { details = true; error = null; });
  }

  void _startNew() {
    for (final c in [nameCtrl, strengthCtrl, genericCtrl, companyCtrl, routeCtrl, doseCtrl, noteCtrl]) {
      c.clear();
    }
    form = null; catalogId = null; morning = noon = night = false; schedule = ''; runDays = 3;
    setState(() { details = true; error = null; });
  }

  void _reset() {
    for (final c in [search, nameCtrl, strengthCtrl, genericCtrl, companyCtrl, routeCtrl, doseCtrl, noteCtrl]) {
      c.clear();
    }
    form = null; catalogId = null; morning = noon = night = false; schedule = ''; runDays = 3;
    saveToList = false; error = null; results = []; debounce?.cancel();
  }

  String get _timerPlus => '${morning ? 1 : 0}+${noon ? 1 : 0}+${night ? 1 : 0}';
  bool get _anySlot => morning || noon || night;

  CareJson _build() {
    final frequency = _anySlot ? _timerPlus : schedule.trim();
    return {
      'name': nameCtrl.text.trim(),
      if ((form ?? '').trim().isNotEmpty) 'form': form!.trim(),
      if (strengthCtrl.text.trim().isNotEmpty) 'strength': strengthCtrl.text.trim(),
      if (genericCtrl.text.trim().isNotEmpty) 'generic': genericCtrl.text.trim(),
      if (companyCtrl.text.trim().isNotEmpty) 'company': companyCtrl.text.trim(),
      if ((catalogId ?? '').isNotEmpty) 'catalogMedicineId': catalogId,
      'route': routeCtrl.text.trim(),
      'dose': doseCtrl.text.trim(),
      'frequency': frequency,
      'durationDays': runDays,
      if (_anySlot) ...{'morning': morning ? 1 : 0, 'noon': noon ? 1 : 0, 'night': night ? 1 : 0},
      if (!_anySlot && schedule.trim().isNotEmpty) 'schedule': schedule.trim(),
      if (noteCtrl.text.trim().isNotEmpty) 'note': noteCtrl.text.trim(),
    };
  }

  void _commit({required bool another}) {
    final built = _build();
    final problems = <String>[
      if ((built['name'] as String).isEmpty) t('ওষুধের নাম দিন', 'Enter the medicine name'),
      if ((built['form'] ?? '').toString().isEmpty) t('ডোজ ফর্ম বাছুন', 'Choose the dosage form'),
      if ((built['dose'] as String).isEmpty) t('মাত্রা দিন (যেমন 1/10 pack)', 'Enter the dose (e.g. 1/10 pack)'),
      if ((built['route'] as String).isEmpty) t('প্রয়োগের পথ বাছুন', 'Choose the route'),
      if ((built['frequency'] as String).isEmpty) t('সকাল/দুপুর/রাত বা অন্য নিয়ম বাছুন', 'Pick morning/noon/night or another rule'),
    ];
    if (problems.isNotEmpty) { setState(() => error = problems.first); return; }
    if (saveToList) {
      final saveMed = <String, dynamic>{
        'name': built['name'], 'form': built['form'],
        if (built['strength'] != null) 'strength': built['strength'],
        if (built['generic'] != null) 'generic': built['generic'],
        if (built['company'] != null) 'company': built['company'],
      };
      widget.onSaveToList(saveMed).catchError((_) => <String, dynamic>{});
    }
    widget.onCommit(built);
    if (another) {
      setState(() { _reset(); details = false; });
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _pickSchedule() async {
    final options = <(String, String)>[
      ('every', t('প্রতি নির্দিষ্ট ঘণ্টায়', 'Every N hours')),
      ('weekly', t('সাপ্তাহিক', 'Weekly')),
      ('single', t('একক ডোজ', 'Single dose')),
      ('sos', t('প্রয়োজন অনুযায়ী', 'As needed')),
      ('clear', t('মুছুন', 'Clear')),
    ];
    final picked = await showDialog<String>(context: context, builder: (dialog) => SimpleDialog(
      title: Text(t('অন্য নিয়ম', 'Another rule')),
      children: [for (final (code, label) in options) SimpleDialogOption(onPressed: () => Navigator.pop(dialog, code), child: Text(label))]));
    if (picked == null || !mounted) return;
    String next = '';
    if (picked == 'every') {
      final input = TextEditingController(text: '8');
      final hours = await showDialog<String>(context: context, builder: (dialog) => AlertDialog(
        title: Text(t('কত ঘণ্টা পর পর?', 'How many hours apart?')),
        content: TextField(controller: input, keyboardType: TextInputType.number),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(t('বাতিল', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialog, input.text), child: Text(t('ঠিক আছে', 'OK')))]));
      input.dispose();
      final n = int.tryParse((hours ?? '').trim());
      if (n == null || n < 1 || n > 72) return;
      next = t('প্রতি $n ঘণ্টায়', 'every $n h');
    } else if (picked == 'weekly') {
      next = t('সাপ্তাহিক', 'weekly');
    } else if (picked == 'single') {
      next = t('একক ডোজ', 'single dose');
    } else if (picked == 'sos') {
      next = t('প্রয়োজন অনুযায়ী', 'as needed');
    }
    setState(() { schedule = next; morning = noon = night = false; });
  }

  String _canonical(DosageKind k) => dosageLabel(true, k);
  List<String> get _formChoices {
    final choices = _formOrder.map(_canonical).toList();
    if ((form ?? '').isNotEmpty && !choices.contains(form)) choices.insert(0, form!);
    return choices;
  }

  @override
  Widget build(BuildContext context) {
    return TelemedTheme(child: Builder(builder: (context) {
      final c = TelemedTheme.of(context).colorScheme;
      return FractionallySizedBox(
        heightFactor: 0.95,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 12, 8, 8), child: Row(children: [
              Expanded(child: Text(details ? t('ওষুধের বিবরণ', 'Medicine details') : t('ওষুধ খুঁজুন', 'Find medicine'),
                style: TelemedTheme.of(context).textTheme.titleMedium)),
              IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.close),
                tooltip: t('বন্ধ', 'Close')),
            ])),
            const Divider(height: 1),
            Expanded(child: details ? _detailsView(c) : _searchView(c)),
            SafeArea(top: false, minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: _bottomBar(c)),
          ]),
        ),
      );
    }));
  }

  Widget _resultTile(CareJson r, {bool isSaved = false}) {
    final c = TelemedTheme.of(context).colorScheme;
    final name = r['name']?.toString() ?? '';
    final form = r['form']?.toString() ?? '';
    final generic = r['generic']?.toString() ?? '';
    final company = r['manufacturer']?.toString() ?? r['company']?.toString() ?? '';
    final strengths = (r['strengths'] as List? ?? const []).whereType<String>().toList();
    final meta = [if (strengths.isNotEmpty) strengths.first, if (generic.isNotEmpty) generic, if (company.isNotEmpty) company]
        .where((x) => x.isNotEmpty).join(' · ');
    return ListTile(
      key: ValueKey('med-result-$name'),
      leading: CircleAvatar(backgroundColor: c.secondaryContainer, child: Icon(dosageIcon(dosageKind(form)), size: 20, color: c.onSecondaryContainer)),
      title: Text(name),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (form.isNotEmpty) Text(formDisplayLabel(form, english: widget.english), style: const TextStyle(fontWeight: FontWeight.w600)),
        if (meta.isNotEmpty) Text(meta),
      ]),
      trailing: isSaved ? const Icon(Icons.bookmark, size: 18) : const Icon(Icons.add, size: 18),
      onTap: () => _select(r),
    );
  }

  Widget _searchView(ColorScheme c) {
    final query = search.text.trim();
    return Column(children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 8), child: TextField(
        key: const ValueKey('med-search'),
        controller: search, autofocus: true, onChanged: _onSearch,
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search), isDense: true,
          hintText: t('নাম, জেনেরিক বা রোগ খুঁজুন', 'Search name, generic or indication'),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))))),
      if (searching) const LinearProgressIndicator(minHeight: 2),
      if (failed) Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(t('অনুসন্ধান ব্যর্থ হয়েছে', 'Search failed'), style: TextStyle(color: c.error))),
      Expanded(child: ListView(children: [
        if (query.length < 2 && saved.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
            child: Text(t('আমার তালিকা', 'My list'), style: const TextStyle(fontWeight: FontWeight.w700))),
          for (final med in saved) _resultTile(med, isSaved: true),
        ],
        if (query.length >= 2 && !searching && results.isEmpty && !failed)
          Padding(padding: const EdgeInsets.all(20), child: Text(
            t('কিছু পাওয়া যায়নি। নিচের বোতাম থেকে নতুন ওষুধ যোগ করুন।', 'Nothing found. Add a new medicine from the button below.'),
            style: TextStyle(color: c.onSurfaceVariant))),
        if (query.length >= 2) for (final r in results) _resultTile(r),
      ])),
    ]);
  }

  Widget _fieldLabel(String label) => Padding(padding: const EdgeInsets.only(bottom: 4),
    child: Text(label, style: TelemedTheme.of(context).textTheme.labelSmall));

  InputDecoration _dec([String? hint]) => InputDecoration(isDense: true, hintText: hint,
    contentPadding: const EdgeInsets.all(TelemedTokens.spaceMD), border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)));

  Widget _slotToggle(Key key, String label, bool on, VoidCallback toggle) {
    final c = TelemedTheme.of(context).colorScheme;
    return Expanded(child: GestureDetector(key: key, onTap: toggle, child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3), padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: on ? c.primaryContainer : c.surface,
        border: Border.all(color: on ? c.primary : c.outline)),
      child: Column(children: [
        Icon(on ? Icons.check_circle : Icons.radio_button_unchecked, color: on ? c.onPrimaryContainer : c.onSurfaceVariant),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: on ? c.onPrimaryContainer : c.onSurfaceVariant)),
      ]))));
  }

  Widget _detailsView(ColorScheme c) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 12), children: [
      _fieldLabel(t('ওষুধের নাম', 'Medicine name')),
      TextField(controller: nameCtrl, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.next,
        decoration: _dec(t('যেমন Moxacil', 'e.g. Moxacil'))),
      const SizedBox(height: 12),
      _fieldLabel(t('ডোজ ফর্ম (আবশ্যক)', 'Dosage form (required)')),
      DropdownButtonFormField<String>(key: ValueKey('form.${form ?? 'null'}'), isExpanded: true,
        initialValue: (form ?? '').isEmpty ? null : form, hint: Text(t('ফর্ম বাছুন', 'Choose form')),
        decoration: _dec(),
        items: [for (final choice in _formChoices)
          DropdownMenuItem(value: choice, child: Row(children: [
            Icon(dosageIcon(dosageKind(choice)), size: 18), const SizedBox(width: 8),
            Flexible(child: Text(dosageLabel(widget.english, dosageKind(choice)), overflow: TextOverflow.ellipsis)),
          ]))],
        onChanged: (v) => setState(() => form = v)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _fieldLabel(t('শক্তি / একক', 'Strength / unit')), TextField(controller: strengthCtrl, decoration: _dec(t('যেমন 250 mg', 'e.g. 250 mg'))),
        ])),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _fieldLabel(t('জেনেরিক', 'Generic')), TextField(controller: genericCtrl, decoration: _dec(t('যেমন Amoxicillin', 'e.g. Amoxicillin'))),
        ])),
      ]),
      const SizedBox(height: 12),
      _fieldLabel(t('কোম্পানি', 'Company')), TextField(controller: companyCtrl, decoration: _dec()),
      const SizedBox(height: 12),
      _fieldLabel(t('প্রয়োগের পথ', 'Route')),
      Wrap(spacing: 6, children: [
        for (final (code, bn, en) in [('IM', 'পেশিতে', 'IM'), ('IV', 'শিরায়', 'IV'), ('PO', 'মুখে', 'Oral')])
          ChoiceChip(key: ValueKey('route-$code'), label: Text(t(bn, en)), selected: routeCtrl.text == code,
            onSelected: (_) => setState(() => routeCtrl.text = code)),
      ]),
      const SizedBox(height: 4),
      TextField(controller: routeCtrl, onChanged: (_) => setState(() {}), decoration: _dec(t('অন্য পথ লিখুন', 'Other route'))),
      const SizedBox(height: 12),
      _fieldLabel(t('মাত্রা', 'Dose')), TextField(key: const ValueKey('med-dose'), controller: doseCtrl, decoration: _dec(t('যেমন 1/10 pack', 'e.g. 1/10 pack'))),
      const SizedBox(height: 12),
      _fieldLabel(t('কখন দিতে হবে', 'When to give')),
      Row(children: [
        _slotToggle(const ValueKey('slot-morning'), t('সকাল', 'Morning'), morning, () => setState(() { morning = !morning; if (morning) schedule = ''; })),
        _slotToggle(const ValueKey('slot-noon'), t('দুপুর', 'Noon'), noon, () => setState(() { noon = !noon; if (noon) schedule = ''; })),
        _slotToggle(const ValueKey('slot-night'), t('রাত', 'Night'), night, () => setState(() { night = !night; if (night) schedule = ''; })),
      ]),
      const SizedBox(height: 6),
      if (_anySlot) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(
        '${digits(_timerPlus)} · ${timingWords({'morning': morning ? 1 : 0, 'noon': noon ? 1 : 0, 'night': night ? 1 : 0}, english: widget.english)}',
        style: const TextStyle(fontWeight: FontWeight.w700))),
      Align(alignment: AlignmentDirectional.centerStart, child: TextButton.icon(
        onPressed: _pickSchedule, icon: const Icon(Icons.schedule, size: 18),
        label: Text(schedule.isEmpty ? t('অন্য নিয়ম', 'Another rule') : t('অন্য নিয়ম: $schedule', 'Rule: $schedule')))),
      const SizedBox(height: 4),
      _fieldLabel(t('কত দিন', 'Days')),
      Row(children: [
        IconButton.filledTonal(onPressed: runDays > 1 ? () => setState(() => runDays--) : null, icon: const Icon(Icons.remove)),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('${digits(runDays)} ${t('দিন', 'days')}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
        IconButton.filledTonal(onPressed: runDays < 365 ? () => setState(() => runDays++) : null, icon: const Icon(Icons.add)),
      ]),
      const SizedBox(height: 8),
      _fieldLabel(t('নির্দেশনা (ঐচ্ছিক)', 'Instruction (optional)')),
      TextField(controller: noteCtrl, maxLines: 2, decoration: _dec(t('খাবারের পর, খালি পেটে…', 'After food, empty stomach…'))),
      const SizedBox(height: 8),
      CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading,
        value: saveToList, onChanged: (v) => setState(() => saveToList = v == true),
        title: Text(t('আমার তালিকায় সংরক্ষণ করুন', 'Save to my list')),
        subtitle: Text(t('শুধু আপনার কাছে থাকবে; সবার ক্যাটালগে যাবে না।', 'Visible only to you; not added to the shared catalogue.'))),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: TextStyle(color: c.error))),
      const SizedBox(height: 8),
    ]);
  }

  Widget _bottomBar(ColorScheme c) {
    if (!details) {
      return SizedBox(width: double.infinity, child: OutlinedButton.icon(
        key: const ValueKey('med-new'),
        onPressed: _startNew, icon: const Icon(Icons.add), style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        label: Text(t('তালিকায় নেই? নতুন ওষুধ যোগ করুন', 'Not listed? Add a new medicine'))));
    }
    return Row(children: [
      Expanded(child: OutlinedButton(key: const ValueKey('med-add-another'), onPressed: () => _commit(another: true),
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: Text(t('যোগ করে আরেকটি', 'Add and another'), textAlign: TextAlign.center))),
      const SizedBox(width: 8),
      Expanded(flex: 2, child: FilledButton(key: const ValueKey('med-add'), onPressed: () => _commit(another: false),
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        child: Text(t('প্রেসক্রিপশনে যোগ করুন', 'Add to prescription'), textAlign: TextAlign.center))),
    ]);
  }
}
