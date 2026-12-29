/// The A4 prescription sheet (R6).
///
/// Bengali needs complex-script shaping (conjuncts, reordered vowel signs), which the `pdf` package's
/// own text layout does not do — a `pw.Text` built prescription turns "প্রাণী" into broken glyph
/// clusters. Every page is therefore painted on a Flutter canvas at 2x, encoded as PNG and placed
/// full-bleed on an A4 page, so the sheet is shaped by the same engine as the app.
///
/// The sheet follows `design-handoff/prescription-design-2026-12-23/prescription-pdf-A.html`: a brand
/// header with a scannable code and the doctor's credentials, a dark date bar, the patient card, a left
/// column of complaint/exam/diagnosis/tests and a right column carrying the medicine table with the
/// morning/noon/night ledger. It paginates: the left column flows card by card, the medicine table
/// repeats its header on each page, and advice, follow-up and the signature land on the final page.
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:qr/qr.dart';

import 'prescription_care.dart';
import 'prescription_verify.dart' show prescriptionQrPayload;
import 'questionnaire_care.dart' show CareJson;

const _ink = Color(0xFF17211F);
const _muted = Color(0xFF465956);
const _teal = Color(0xFF0F766E);
const _tealDeep = Color(0xFF0F5E58);
const _bandBg = Color(0xFFE6F4F2);
const _barBg = Color(0xFF1F3D3A);
const _hair = Color(0xFFCFE4E1);
const _frame = Color(0xFF9FCFC9);
const _fontFamily = 'TelemedPdfBengali';

const double _pageW = 595.28, _pageH = 841.89;
const double _side = 24, _gap = 12, _leftW = 165;
const double _rightW = _pageW - _side * 2 - _leftW - _gap;
const double _headerH = 110, _barH = 18, _contH = 34, _footerH = 60;
const double _rowMainPad = 12;

bool _fontReady = false;
Future<void> _ensureFont() async {
  if (_fontReady) return;
  final loader = FontLoader(_fontFamily)
    ..addFont(rootBundle.load('packages/telemed_mobile/assets/NotoSansBengali.ttf'));
  await loader.load();
  _fontReady = true;
}

/// Builds the printable sheet and returns the PDF bytes.
Future<Uint8List> buildPrescriptionPdf({required CareJson rx, required bool english}) async {
  final pages = await renderPrescriptionPagePngs(rx: rx, english: english);
  final doc = pw.Document();
  for (final png in pages) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill),
    ));
  }
  return doc.save();
}

/// The sheet painted one A4 page per element, as PNG at 2x. Exposed because the same pages are the
/// sample artefacts shipped with a build and the quickest way to eyeball a layout change.
Future<List<Uint8List>> renderPrescriptionPagePngs({required CareJson rx, required bool english}) async {
  await _ensureFont();
  return _PrescriptionSheet(rx: rx, english: english).pages();
}

TextSpan _span(String text, {double size = 9, FontWeight weight = FontWeight.w400, Color color = _ink, double height = 1.42}) =>
    TextSpan(text: text, style: TextStyle(fontFamily: _fontFamily, fontSize: size, height: height, fontWeight: weight, color: color));

TextPainter _painter(InlineSpan span, double width, {TextAlign align = TextAlign.left}) {
  final p = TextPainter(text: span, textDirection: TextDirection.ltr, textAlign: align);
  p.layout(maxWidth: width);
  return p;
}

double _lineH(String text, double width, {double size = 8, FontWeight weight = FontWeight.w400, TextAlign align = TextAlign.left}) {
  final p = _painter(_span(text, size: size, weight: weight), width, align: align);
  final h = p.height;
  p.dispose();
  return h;
}

double _richH(InlineSpan span, double width) {
  final p = _painter(span, width);
  final h = p.height;
  p.dispose();
  return h;
}

void _drawText(ui.Canvas canvas, String text, double x, double y, double width,
    {double size = 8, FontWeight weight = FontWeight.w400, Color color = _ink, TextAlign align = TextAlign.left, double height = 1.42}) {
  final p = _painter(_span(text, size: size, weight: weight, color: color, height: height), width, align: align);
  p.paint(canvas, Offset(x, y));
  p.dispose();
}

double _drawRichH(ui.Canvas canvas, InlineSpan span, double x, double y, double width, {TextAlign align = TextAlign.left}) {
  final p = _painter(span, width, align: align);
  final h = p.height;
  p.paint(canvas, Offset(x, y));
  p.dispose();
  return h;
}

double _drawTextH(ui.Canvas canvas, String text, double x, double y, double width,
    {double size = 8, FontWeight weight = FontWeight.w400, Color color = _ink, TextAlign align = TextAlign.left, double height = 1.42}) {
  final p = _painter(_span(text, size: size, weight: weight, color: color, height: height), width, align: align);
  final h = p.height;
  p.paint(canvas, Offset(x, y));
  p.dispose();
  return h;
}

/// A single line centred in a cell of [height], both axes.
void _drawCell(ui.Canvas canvas, String text, double x, double top, double width, double height,
    {double size = 9, FontWeight weight = FontWeight.w400}) {
  final p = _painter(_span(text, size: size, weight: weight), width, align: TextAlign.center);
  p.paint(canvas, Offset(x, top + (height - p.height) / 2));
  p.dispose();
}

String _bn(Object? value) => '${value ?? ''}'.replaceAllMapped(RegExp(r'[0-9]'), (m) => '০১২৩৪৫৬৭৮৯'[int.parse(m[0]!)]);

const _bnMonths = ['জানুয়ারি', 'ফেব্রুয়ারি', 'মার্চ', 'এপ্রিল', 'মে', 'জুন', 'জুলাই', 'আগস্ট', 'সেপ্টেম্বর', 'অক্টোবর', 'নভেম্বর', 'ডিসেম্বর'];
const _enMonths = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

double _measureW(String text, {double size = 8, FontWeight weight = FontWeight.w400}) {
  final p = _painter(_span(text, size: size, weight: weight), 1000);
  final w = p.width;
  p.dispose();
  return w;
}

Paint _stroke(Color color, [double width = 0.8]) {
  final paint = Paint();
  paint.color = color;
  paint.style = PaintingStyle.stroke;
  paint.strokeWidth = width;
  return paint;
}

class _Card {
  _Card({required this.title, required this.lines, required this.bg, required this.border, required this.head});
  final String title;
  final List<String> lines;
  final Color bg, border, head;
  static const double _padX = 10, _padY = 7;

  double height(double width) {
    var h = _padY + _lineH(title, width - _padX * 2, size: 8.8, weight: FontWeight.w700) + 2;
    for (final line in lines) {
      h += _lineH(line, width - _padX * 2, size: 7.6) + 1;
    }
    return h + _padY;
  }

  void draw(ui.Canvas canvas, double x, double y, double width) {
    final h = height(width);
    final rect = Rect.fromLTWH(x, y, width, h);
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(7));
    canvas.drawRRect(shape, Paint()..color = bg);
    canvas.drawRRect(shape, _stroke(border));
    var cy = y + _padY;
    cy += _drawTextH(canvas, title, x + _padX, cy, width - _padX * 2, size: 8.8, weight: FontWeight.w700, color: head) + 2;
    for (final line in lines) {
      cy += _drawTextH(canvas, line, x + _padX, cy, width - _padX * 2, size: 7.6) + 1;
    }
  }
}

class _MedRow {
  _MedRow({required this.index, required this.med, required this.english});
  final int index;
  final Map med;
  final bool english;

  String get _name => '${med['name'] ?? ''}'.trim();
  String get _strength => '${med['strength'] ?? ''}'.trim();
  String get _generic => '${med['generic'] ?? ''}'.trim();
  String get _form => '${med['form'] ?? ''}'.trim();
  String get _note => '${med['note'] ?? ''}'.trim();
  ({int morning, int noon, int night}) get _slots => medicineSlots(med);
  bool get _hasSlots => _slots.morning + _slots.noon + _slots.night > 0;
  String get _schedule => '${med['schedule'] ?? (med['frequency'] ?? '')}'.trim();

  String get _doseLine {
    final bits = <String>[
      '${med['dose'] ?? ''}'.trim(),
      _routeText,
      if (_hasSlots) timingWords(med, english: english) else if (_schedule.isNotEmpty) _schedule,
      _note,
    ].where((x) => x.isNotEmpty).toList();
    return bits.join(' · ');
  }

  String get _routeText => switch ('${med['route'] ?? ''}') {
        'IM' => english ? 'IM' : 'পেশিতে',
        'IV' => english ? 'IV' : 'শিরায়',
        'PO' => english ? 'Oral' : 'মুখে',
        final other => other,
      };

  // The chip colours come from `dosageChipColors` so the sheet and the app show the same colour for a
  // given form. Pages are painted by Flutter, so the app's own colour helpers are reusable here.
  ({Color bg, Color fg}) get _chipColors => dosageChipColors(dosageKind(_form));

  static const double _chipH = 13;
  static const double timingW = 38, daysW = 44;
  double mainWidth(double width) => width - timingW * 3 - daysW;

  InlineSpan get _titleSpan => TextSpan(children: [
        _span('${english ? index : _bn(index)}. ', size: 10.5, weight: FontWeight.w700),
        _span(_name.isEmpty ? (english ? 'Medicine' : 'ওষুধ') : _name, size: 10.5, weight: FontWeight.w700),
        if (_strength.isNotEmpty) _span('  $_strength', size: 7.5, color: _muted),
      ]);

  double height(double width) {
    final mainW = mainWidth(width) - _rowMainPad * 2;
    var h = 6 + _richH(_titleSpan, mainW);
    if (_generic.isNotEmpty) h += 1 + _lineH(_generic, mainW, size: 7.5);
    h += 3 + _chipH + 1 + _lineH(_doseLine, mainW, size: 7.5) + 6;
    return h;
  }

  void draw(ui.Canvas canvas, double x, double y, double width) {
    final h = height(width);
    final mainW = mainWidth(width);
    final sep = _stroke(_hair);
    for (var i = 0; i < 4; i++) {
      final sx = x + mainW + timingW * i;
      canvas.drawLine(Offset(sx, y), Offset(sx, y + h), sep);
    }
    canvas.drawLine(Offset(x, y), Offset(x, y + h), sep);
    canvas.drawLine(Offset(x + width, y), Offset(x + width, y + h), sep);
    canvas.drawLine(Offset(x, y + h), Offset(x + width, y + h), sep);
    var cy = y + 6;
    cy += _drawRichH(canvas, _titleSpan, x + _rowMainPad, cy, mainW - _rowMainPad * 2);
    if (_generic.isNotEmpty) {
      cy += 1 + _drawTextH(canvas, _generic, x + _rowMainPad, cy, mainW - _rowMainPad * 2, size: 7.5, color: _muted);
    }
    cy += 3;
    if (_form.isNotEmpty) {
      final chip = _chipColors;
      final label = formDisplayLabel(_form, english: english);
      final w = _measureW(label, size: 7.2, weight: FontWeight.w600) + 16;
      final r = RRect.fromRectAndRadius(Rect.fromLTWH(x + _rowMainPad, cy, w, _chipH), const Radius.circular(4));
      canvas.drawRRect(r, Paint()..color = chip.bg);
      _drawText(canvas, label, x + _rowMainPad + 8, cy + 2.2, w - 12, size: 7.2, weight: FontWeight.w600, color: chip.fg);
      cy += _chipH;
    }
    cy += 1;
    _drawTextH(canvas, _doseLine, x + _rowMainPad, cy, mainW - _rowMainPad * 2, size: 7.5);

    final slots = _slots;
    final counts = [slots.morning, slots.noon, slots.night];
    for (var i = 0; i < 3; i++) {
      final cellX = x + mainW + timingW * i;
      final value = _hasSlots ? '${english ? counts[i] : _bn(counts[i])}' : '—';
      _drawCell(canvas, value, cellX, y, timingW, h, size: 18, weight: FontWeight.w700);
    }
    final days = med['durationDays'];
    _drawCell(canvas, days == null ? '—' : '${english ? days : _bn(days)} ${english ? 'days' : 'দিন'}',
        x + mainW + timingW * 3, y, daysW, h, size: 7.6, weight: FontWeight.w700);
  }
}

class _PagePlan {
  _PagePlan(this.index);
  final int index;
  final List<_Card> cards = [];
  final List<_MedRow> rows = [];
  final List<_Card> rightCards = [];
  bool tableHeader = false;
}

class _PrescriptionSheet {
  _PrescriptionSheet({required this.rx, required this.english});
  final CareJson rx;
  final bool english;

  String t(String bn, String en) => english ? en : bn;
  Map get _data => rx['data'] is Map ? rx['data'] as Map : const {};
  Map _sec(String key) => _data[key] is Map ? _data[key] as Map : const {};
  List<Map> get _meds => (_data['medicines'] as List? ?? []).whereType<Map>().toList();
  String get _serial => '${rx['serial'] ?? '—'}';
  /// The opaque token the QR carries (R10), and the doctor's printed ID. Empty on a payload that
  /// predates R10; the sheet then falls back to the serial.
  String get _verifyToken => '${rx['verifyToken'] ?? ''}'.trim();
  String get _doctorPublicId => '${rx['doctorPublicId'] ?? ''}'.trim();
  int get _version => (rx['version'] as num?)?.toInt() ?? 1;
  DateTime get _date {
    final raw = rx['submittedAt']?.toString();
    return DateTime.tryParse(raw ?? '')?.toLocal() ?? DateTime.now();
  }

  String _fmtDate(DateTime d) => english
      ? '${d.day} ${_enMonths[d.month - 1]} ${d.year}'
      : '${_bn(d.day)} ${_bnMonths[d.month - 1]} ${_bn(d.year)}';

  List<_Card> _leftCards() {
    final out = <_Card>[];
    final history = _sec('history');
    final complaint = '${history['complaint'] ?? ''}'.trim();
    final duration = history['durationDays'];
    if (complaint.isNotEmpty || duration != null) {
      out.add(_Card(
        title: t('প্রধান সমস্যা', 'Chief complaint'),
        lines: [
          for (final line in complaint.split('\n'))
            if (line.trim().isNotEmpty) '• ${line.trim()}',
          if (duration != null) '• ${t('স্থায়িত্ব', 'Duration')}: ${english ? duration : _bn(duration)} ${t('দিন', 'days')}',
        ],
        bg: const Color(0xFFFFF6E0), border: const Color(0xFFEDD28F), head: const Color(0xFF7A5200),
      ));
    }
    final signs = (_data['clinicalSigns'] as List? ?? []).whereType<Object>().map((e) => '• $e').toList();
    if (signs.isNotEmpty) {
      out.add(_Card(title: t('লক্ষণ', 'Clinical signs'), lines: signs,
          bg: const Color(0xFFF2EDFC), border: const Color(0xFFCDBCF0), head: const Color(0xFF4C2F91)));
    }
    final vitals = vitalLines(english, _sec('vitals'));
    if (vitals.isNotEmpty) {
      out.add(_Card(title: t('শারীরিক পরীক্ষা', 'Physical examination'), lines: vitals,
          bg: const Color(0xFFF2EDFC), border: const Color(0xFFCDBCF0), head: const Color(0xFF4C2F91)));
    }
    final dx = _sec('diagnosis');
    final tentative = (dx['tentative'] as List? ?? []).whereType<Object>().map((e) => e.toString()).toList();
    final confirmed = (dx['confirmed'] as List? ?? []).whereType<Object>().map((e) => e.toString()).toList();
    if (tentative.isNotEmpty || confirmed.isNotEmpty) {
      out.add(_Card(
        title: t('রোগ নির্ণয়', 'Diagnosis'),
        lines: [
          '${t('সন্দেহজনক', 'Tentative')}: ${tentative.isEmpty ? '—' : tentative.join(', ')}',
          '${t('নিশ্চিত', 'Confirmed')}: ${confirmed.isEmpty ? '—' : confirmed.join(', ')}',
        ],
        bg: const Color(0xFFFDECEE), border: const Color(0xFFEFB8BF), head: const Color(0xFF8F1F31),
      ));
    }
    final tests = (_data['tests'] as List? ?? []).whereType<Object>().map((e) => '• $e').toList();
    if (tests.isNotEmpty) {
      out.add(_Card(title: t('পরীক্ষার পরামর্শ', 'Tests advised'), lines: tests,
          bg: const Color(0xFFEEF1F4), border: const Color(0xFFC6CED8), head: const Color(0xFF34465C)));
    }
    return out;
  }

  List<_Card> _rightCards() {
    final out = <_Card>[];
    final advice = '${_data['advice'] ?? ''}'.trim();
    if (advice.isNotEmpty) {
      out.add(_Card(title: t('পরামর্শ', 'Advice'),
          lines: [for (final line in advice.split('\n')) if (line.trim().isNotEmpty) '• ${line.trim()}'],
          bg: const Color(0xFFECF8EA), border: const Color(0xFFB4DCAE), head: const Color(0xFF215C1C)));
    }
    final days = rx['followUpDays'];
    final at = DateTime.tryParse(rx['followUpAt']?.toString() ?? '');
    if (days != null || at != null) {
      out.add(_Card(
        title: t('ফলো-আপ', 'Follow-up'),
        lines: [
          [
            if (days != null) '${english ? days : _bn(days)} ${t('দিন পর', 'days')}',
            if (at != null) '(${_fmtDate(at.toLocal())})',
          ].join(' '),
        ],
        bg: const Color(0xFFE9ECFB), border: const Color(0xFFBCC4EE), head: const Color(0xFF2A3784),
      ));
    }
    return out;
  }

  final List<String> _patientFields = const ['ownerName', 'animalName', 'species', 'breed', 'sex', 'ageText', 'weightKg', 'tagNumber'];

  String _patientValue(String key) {
    final patient = _sec('patient');
    return switch (key) {
      'ownerName' => '${patient['ownerName'] ?? ''}'.trim(),
      'animalName' => '${patient['animalName'] ?? ''}'.trim(),
      'species' => '${patient['species'] ?? ''}'.trim(),
      'breed' => '${patient['breed'] ?? ''}'.trim(),
      'sex' => patient['sex'] == null ? '' : sexLabel(english, patient['sex']),
      'ageText' => '${patient['ageText'] ?? ''}'.trim(),
      'weightKg' => _sec('vitals')['weightKg'] == null
          ? ''
          : '${english ? _sec('vitals')['weightKg'] : _bn(_sec('vitals')['weightKg'])} ${t('কেজি', 'kg')}',
      'tagNumber' => '${patient['tagNumber'] ?? ''}'.trim(),
      _ => '',
    };
  }

  String _patientLabel(String key) => switch (key) {
        'ownerName' => t('মালিক', 'Owner'),
        'animalName' => t('প্রাণীর নাম', 'Animal'),
        'species' => t('প্রজাতি', 'Species'),
        'breed' => t('জাত', 'Breed'),
        'sex' => t('লিঙ্গ', 'Sex'),
        'ageText' => t('বয়স', 'Age'),
        'weightKg' => t('ওজন', 'Weight'),
        'tagNumber' => t('ট্যাগ', 'Tag'),
        _ => key,
      };

  double get _patientH {
    final cellW = (_pageW - _side * 2 - 24) / 4;
    var h = 16.0 + 7;
    for (var row = 0; row < 2; row++) {
      var rowH = 0.0;
      for (var col = 0; col < 4; col++) {
        final key = _patientFields[row * 4 + col];
        final value = _patientValue(key).isEmpty ? '—' : _patientValue(key);
        final span = TextSpan(children: [
          _span('${_patientLabel(key)}: ', size: 7.4, color: _muted),
          _span(value, size: 7.4, weight: FontWeight.w700),
        ]);
        final lh = _richH(span, cellW);
        if (lh > rowH) rowH = lh;
      }
      h += rowH + 3;
    }
    return h + 2;
  }

  double get _contentTopFirst => _headerH + _barH + _patientH + 10;
  double _contentTop(int pageIndex) => pageIndex == 0 ? _contentTopFirst : _contH + 10;
  double get _contentBottom => _pageH - _footerH;

  List<_PagePlan> _plan() {
    final plans = <_PagePlan>[];
    _PagePlan at(int i) {
      while (plans.length <= i) {
        plans.add(_PagePlan(plans.length));
      }
      return plans[i];
    }

    var page = 0;
    var y = _contentTop(0);
    for (final card in _leftCards()) {
      final h = card.height(_leftW);
      if (y + h > _contentBottom && y > _contentTop(page)) {
        page++;
        y = _contentTop(page);
      }
      at(page).cards.add(card);
      y += h + 8;
    }

    final rows = [for (var i = 0; i < _meds.length; i++) _MedRow(index: i + 1, med: _meds[i], english: english)];
    final tableHeaderH = _tableHeaderH;
    var rp = 0;
    var ry = _contentTop(0) + tableHeaderH;
    if (rows.isNotEmpty) at(0).tableHeader = true;
    for (final row in rows) {
      final h = row.height(_tableW(rp));
      if (ry + h > _contentBottom && ry > _contentTop(rp) + tableHeaderH) {
        rp++;
        at(rp).tableHeader = true;
        ry = _contentTop(rp) + tableHeaderH;
      }
      at(rp).rows.add(row);
      ry += h;
    }
    for (final block in _rightCards()) {
      final h = block.height(_tableW(rp));
      if (ry + 8 + h > _contentBottom) {
        rp++;
        ry = _contentTop(rp);
      }
      at(rp).rightCards.add(block);
      ry += h + 8;
    }
    return plans;
  }

  /// The medicine table sits beside the clinical column on the first page and takes the whole width on
  /// the continuation pages, where that column is empty (R6).
  double _tableX(int pageIndex) => pageIndex == 0 ? _side + _leftW + _gap : _side;
  double _tableW(int pageIndex) => pageIndex == 0 ? _rightW : _pageW - _side * 2;

  static const double _tableHeaderH = 33;

  Future<List<Uint8List>> pages() async {
    final plans = _plan();
    final out = <Uint8List>[];
    for (var i = 0; i < plans.length; i++) {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder)..scale(2);
      _drawPage(canvas, plans[i], i, plans.length);
      final picture = recorder.endRecording();
      final image = await picture.toImage((_pageW * 2).round(), (_pageH * 2).round());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      out.add(data!.buffer.asUint8List());
    }
    return out;
  }

  void _drawPage(ui.Canvas canvas, _PagePlan page, int index, int total) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, _pageW, _pageH), Paint()..color = Colors.white);
    if (index == 0) {
      _drawHeader(canvas);
      _drawBar(canvas);
      _drawPatient(canvas, _headerH + _barH);
    } else {
      _drawContinuation(canvas);
    }
    final top = _contentTop(index);
    var y = top;
    for (final card in page.cards) {
      final h = card.height(_leftW);
      card.draw(canvas, _side, y, _leftW);
      y += h + 8;
    }
    var ry = top;
    final tableX = _tableX(index), tableW = _tableW(index);
    if (page.tableHeader) {
      _drawTableHeader(canvas, tableX, tableW, ry);
      ry += _tableHeaderH;
    }
    for (final row in page.rows) {
      row.draw(canvas, tableX, ry, tableW);
      ry += row.height(tableW);
    }
    for (final block in page.rightCards) {
      block.draw(canvas, tableX, ry + 8, tableW);
      ry += block.height(tableW) + 8;
    }
    _drawFooter(canvas, index, total);
  }

  void _drawHeader(ui.Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, _pageW, _headerH), Paint()..color = _bandBg);
    canvas.drawRect(const Rect.fromLTWH(0, _headerH - 4, _pageW, 4), Paint()..color = _teal);
    var y = 14.0;
    y += _drawTextH(canvas, 'প্রাণী ডাক্তার', _side, y, 220, size: 21, weight: FontWeight.w700, color: _tealDeep, height: 1.2);
    y += _drawTextH(canvas, t('Prani Doctor · টেলি-ভেটেরিনারি সেবা', 'Prani Doctor · Tele-veterinary care'), _side, y, 220,
        size: 9, weight: FontWeight.w600);
    y += _drawTextH(canvas, t('গবাদিপশু · পোষা প্রাণী · পাখি', 'Livestock · Pets · Birds'), _side, y, 220, size: 8);
    _drawTextH(canvas, 'pranidoctor.com', _side, y, 220, size: 8);

    const boxW = 66.0;
    final boxX = _pageW / 2 - boxW / 2;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(boxX, 8, boxW, boxW), const Radius.circular(6)),
        Paint()..color = Colors.white);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(boxX, 8, boxW, boxW), const Radius.circular(6)), _stroke(_frame));
    // R10: the code carries the opaque verification token and nothing else. A row without one (an
    // unsubmitted draft never reaches this sheet) prints the serial alone, and the app accepts a typed
    // serial, so the sheet stays verifiable either way.
    if (_verifyToken.isNotEmpty) {
      _drawQr(canvas, prescriptionQrPayload(_verifyToken), boxX + 6, 14, boxW - 12);
    }
    _drawTextH(canvas, _serial, boxX - 40, boxW + 10, boxW + 80, size: 8.5, weight: FontWeight.w700, align: TextAlign.center);
    _drawTextH(canvas, t('অ্যাপে স্ক্যান করে যাচাই করুন', 'Scan in the app to verify'), boxX - 45, boxW + 21, boxW + 90,
        size: 6.8, color: _muted, align: TextAlign.center);

    const dx = _pageW - _side - 190.0;
    var dy = 14.0;
    dy += _drawTextH(canvas, '${rx['doctorName'] ?? '—'}', dx, dy, 190, size: 14, weight: FontWeight.w700, align: TextAlign.right);
    final degree = '${rx['doctorDegree'] ?? ''}'.trim();
    final spec = '${rx['doctorSpecialization'] ?? ''}'.trim();
    final license = '${rx['doctorLicense'] ?? ''}'.trim();
    if (degree.isNotEmpty) dy += _drawTextH(canvas, degree, dx, dy, 190, size: 8.5, align: TextAlign.right);
    if (spec.isNotEmpty) dy += _drawTextH(canvas, spec, dx, dy, 190, size: 8.5, align: TextAlign.right);
    if (license.isNotEmpty) {
      dy += _drawTextH(canvas, '${t('বিভিসি রেজি. নং', 'BVC reg. no')}: $license', dx, dy, 190, size: 8.5, align: TextAlign.right);
    }
    // R10: the doctor's printed ID, so a scan and a signature block name the same person.
    if (_doctorPublicId.isNotEmpty) {
      _drawTextH(canvas, '${t('ডাক্তার আইডি', 'Doctor ID')}: $_doctorPublicId', dx, dy, 190,
          size: 8.5, weight: FontWeight.w700, align: TextAlign.right);
    }
  }

  void _drawQr(ui.Canvas canvas, String data, double x, double y, double size) {
    final code = QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.L);
    final image = QrImage(code);
    final count = image.moduleCount;
    final module = size / count;
    final dark = Paint()..color = const Color(0xFF111111);
    canvas.drawRect(Rect.fromLTWH(x, y, size, size), Paint()..color = Colors.white);
    for (var r = 0; r < count; r++) {
      for (var c = 0; c < count; c++) {
        if (image.isDark(r, c)) {
          // Half a module of overlap hides seams between neighbouring dark modules after rasterising.
          canvas.drawRect(Rect.fromLTWH(x + c * module, y + r * module, module + 0.3, module + 0.3), dark);
        }
      }
    }
  }

  void _drawBar(ui.Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, _headerH, _pageW, _barH), Paint()..color = _barBg);
    final cy = _headerH + 4.5;
    _drawText(canvas, '${t('তারিখ', 'Date')}: ${_fmtDate(_date)}', _side, cy, 200, size: 8, color: Colors.white);
    _drawText(canvas, '${t('পরামর্শের ধরন', 'Consultation')}: ${t('অনলাইন পরামর্শ', 'Online consultation')}',
        _pageW / 2 - 90, cy, 180, size: 8, color: Colors.white, align: TextAlign.center);
    _drawText(canvas, '${t('সংস্করণ', 'Version')}: ${english ? _version : _bn(_version)}', _pageW - _side - 120, cy, 120,
        size: 8, color: Colors.white, align: TextAlign.right);
  }

  void _drawPatient(ui.Canvas canvas, double y) {
    final w = _pageW - _side * 2;
    final h = _patientH;
    final rect = Rect.fromLTWH(_side, y + 8, w, h);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(7));
    canvas.drawRRect(rrect, Paint()..color = const Color(0xFFF5F9FF));
    canvas.drawRRect(rrect, _stroke(const Color(0xFFA9C6EE)));
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(Rect.fromLTWH(_side, y + 8, w, 16), Paint()..color = const Color(0xFFDBE9FB));
    canvas.restore();
    _drawText(canvas, t('রোগী ও মালিকের তথ্য', 'Patient and owner'), _side + 10, y + 11.5, w - 20,
        size: 8.5, weight: FontWeight.w700, color: const Color(0xFF17457F));
    final cellW = (w - 24) / 4;
    var cy = y + 8 + 16 + 4;
    for (var row = 0; row < 2; row++) {
      var rowH = 0.0;
      for (var col = 0; col < 4; col++) {
        final key = _patientFields[row * 4 + col];
        final value = _patientValue(key).isEmpty ? '—' : _patientValue(key);
        final span = TextSpan(children: [
          _span('${_patientLabel(key)}: ', size: 7.4, color: _muted),
          _span(value, size: 7.4, weight: FontWeight.w700),
        ]);
        final p = _painter(span, cellW);
        p.paint(canvas, Offset(_side + 12 + col * cellW, cy));
        if (p.height > rowH) rowH = p.height;
        p.dispose();
      }
      cy += rowH + 3;
    }
  }

  void _drawTableHeader(ui.Canvas canvas, double x, double w, double y) {
    final mainW = w - _MedRow.timingW * 3 - _MedRow.daysW;
    final headerH = _tableHeaderH;
    canvas.drawRRect(
        RRect.fromRectAndCorners(Rect.fromLTWH(x, y, w, headerH), topLeft: const Radius.circular(7), topRight: const Radius.circular(7)),
        Paint()..color = _teal);
    // "Rx": the Bengali font has no ℞, and a missing-glyph box is worse than the plain Latin mark.
    _drawText(canvas, 'Rx', x + 10, y + 2, 24, size: 12, weight: FontWeight.w700, color: Colors.white);
    _drawText(canvas, t('ওষুধ · সকাল + দুপুর + রাত', 'Medicine · morning + noon + night'), x + 34, y + 4.5, w - 44,
        size: 8.5, weight: FontWeight.w600, color: Colors.white);
    final hy = y + 17;
    final columns = [t('সকাল', 'Morning'), t('দুপুর', 'Noon'), t('রাত', 'Night'), t('দিন', 'Days')];
    final widths = [_MedRow.timingW, _MedRow.timingW, _MedRow.timingW, _MedRow.daysW];
    canvas.drawRect(Rect.fromLTWH(x, hy, w, 16), Paint()..color = _bandBg);
    _drawText(canvas, t('ওষুধ ও সেবনবিধি', 'Medicine and directions'), x + _rowMainPad, hy + 4, mainW - _rowMainPad * 2,
        size: 7.2, weight: FontWeight.w700);
    var cx = x + mainW;
    for (var i = 0; i < 4; i++) {
      _drawText(canvas, columns[i], cx, hy + 4, widths[i], size: 7.2, weight: FontWeight.w700, align: TextAlign.center);
      cx += widths[i];
    }
    canvas.drawRect(Rect.fromLTWH(x, hy + 16, w, 0.8), Paint()..color = _frame);
  }

  void _drawContinuation(ui.Canvas canvas) {
    canvas.drawRect(const Rect.fromLTWH(0, 0, _pageW, _contH), Paint()..color = _bandBg);
    canvas.drawRect(const Rect.fromLTWH(0, _contH - 3, _pageW, 3), Paint()..color = _teal);
    _drawText(canvas, 'প্রাণী ডাক্তার', _side, 8, 160, size: 12, weight: FontWeight.w700, color: _tealDeep);
    final patient = _sec('patient');
    final who = [patient['animalName'], patient['ownerName']].whereType<Object>().map((e) => e.toString()).join(' · ');
    _drawText(canvas, '$_serial · ${t('সংস্করণ', 'Version')} ${english ? _version : _bn(_version)} · $who',
        _pageW / 2 - 150, 10, 300, size: 8, align: TextAlign.center, color: _muted);
  }

  void _drawFooter(ui.Canvas canvas, int index, int total) {
    final strip = _pageH - 18;
    canvas.drawRect(Rect.fromLTWH(_side, strip, _pageW - _side * 2, 0.8), Paint()..color = const Color(0xFFC6D8D5));
    _drawText(canvas, t('এই প্রেসক্রিপশনটি দূর থেকে দেওয়া পরামর্শের ভিত্তিতে তৈরি।', 'This prescription is based on a remote consultation.'),
        _side, strip + 4, 330, size: 7.2, color: _muted);
    _drawText(canvas, '${t('পৃষ্ঠা', 'Page')} ${english ? index + 1 : _bn(index + 1)}/${english ? total : _bn(total)}',
        _pageW - _side - 90, strip + 4, 90, size: 7.2, color: _muted, align: TextAlign.right);
    if (index != total - 1) return;
    final y = _pageH - _footerH + 4;
    _drawTextH(canvas,
        t('সত্যতা যাচাই করতে প্রাণী ডাক্তার অ্যাপে কিউআর কোড স্ক্যান করুন।', 'Scan the code in the Prani Doctor app to verify this sheet.'),
        _side, y, 320, size: 7.2, color: _muted);
    const sigW = 190.0;
    final sigX = _pageW - _side - sigW;
    canvas.drawRect(Rect.fromLTWH(sigX, y + 12, sigW, 0.8), Paint()..color = _ink);
    _drawText(canvas, '${rx['doctorName'] ?? ''}', sigX, y + 16, sigW, size: 9, weight: FontWeight.w700, align: TextAlign.center);
    final license = '${rx['doctorLicense'] ?? ''}'.trim();
    _drawText(canvas, license.isEmpty ? t('স্বাক্ষর', 'Signature') : '${t('স্বাক্ষর · রেজি.', 'Signature · reg.')} $license',
        sigX, y + 28, sigW, size: 7, color: _muted, align: TextAlign.center);
    if (_doctorPublicId.isNotEmpty) {
      _drawText(canvas, '${t('ডাক্তার আইডি', 'Doctor ID')}: $_doctorPublicId', sigX, y + 36, sigW,
          size: 7, color: _muted, align: TextAlign.center);
    }
  }
}
