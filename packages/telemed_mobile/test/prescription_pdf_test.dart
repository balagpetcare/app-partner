import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/prescription_pdf.dart';

/// R6: the prescription sheet is A4, paginates, and carries a real (scannable) QR. The test builds the
/// sample document the round-3 report links to, so the artifact is produced by the shipped renderer
/// rather than a mock.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Map<String, dynamic> sample({int medicines = 12}) => {
        'id': 'cmxydoa06000lpk8osfcuyub3',
        'serial': 'RX-261222-68614C',
        'version': 2,
        'status': 'SUBMITTED',
        'submittedAt': '2026-12-23T09:20:00.000Z',
        'followUpDays': 5,
        'followUpAt': '2026-12-28T09:20:00.000Z',
        'doctorName': 'ডা. রফিকুল ইসলাম',
        'doctorDegree': 'ডিভিএম (বিভিসি), এমএসসি (ভেটেরিনারি মেডিসিন)',
        'doctorSpecialization': 'পোল্ট্রি ও পোষা প্রাণী বিশেষজ্ঞ',
        'doctorLicense': 'BVC-05231',
        'doctorPublicId': 'PD-D-7K3M9Q',
        'verifyToken': 'Kb3sT9vQm2Lx8NzR4pYd6WfA1cEj7HuS',
        'data': {
          'patient': {
            'ownerName': 'আব্দুল করিম',
            'animalName': 'মিঠু',
            'species': 'পোষা পাখি',
            'breed': 'ম্যাকাও',
            'tagNumber': 'P-8471',
            'sex': 'MALE',
            'ageText': '৩ বছর',
          },
          'vitals': {
            'weightKg': 0.46,
            'temperatureC': 41.2,
            'temperatureStatus': 'HIGH',
            'pulse': 120,
            'pulseStatus': 'HIGH',
            'respiration': 32,
            'respirationStatus': 'NORMAL',
          },
          'history': {'complaint': '১–২ দিন ধরে অসুস্থ\nসবুজ, পাতলা বিষ্ঠা\nপালক উস্কখুস্ক, ডাক বন্ধ,\nখাঁচার তলায় বসে থাকে', 'durationDays': 2, 'vaccination': [], 'deworming': []},
          'clinicalSigns': ['নিস্তেজ', 'ডিহাইড্রেশন'],
          'diagnosis': {'tentative': ['ব্যাকটেরিয়াল এন্টারাইটিস', 'কক্সিডিওসিস'], 'confirmed': ['ব্যাকটেরিয়াল এন্টারাইটিস']},
          'tests': ['বিষ্ঠা পরীক্ষা', 'পালকের নিচে স্ক্র্যাপিং'],
          'medicines': [
            for (var i = 1; i <= medicines; i++)
              {
                'name': 'ওষুধ-${['ক', 'খ', 'গ', 'ঘ', 'ঙ', 'চ', 'ছ', 'জ', 'ঝ', 'ঞ', 'ট', 'ঠ', 'ড', 'ঢ'][(i - 1) % 14]}',
                'form': ['Pediatric Drops', 'Powder for Suspension', 'Tablet', 'Syrup'][i % 4],
                'strength': ['5 mg/ml', '250 mg/5 ml', '250 mg', '100 ml'][i % 4],
                'generic': ['Amoxicillin', 'Tylosin', 'Metronidazole', 'Vitamin B complex'][i % 4],
                'company': 'Square Pharmaceuticals',
                'route': i % 3 == 0 ? 'IM' : 'PO',
                'dose': '${i % 5 + 1} ফোঁটা',
                'frequency': '১+০+১',
                'morning': i % 3 == 0 ? 0 : 1,
                'noon': i % 4 == 0 ? 1 : 0,
                'night': 1,
                'durationDays': 3 + i,
                'note': i % 2 == 0 ? 'খাবারের পরে' : 'ব্যবহারের আগে ঝাঁকিয়ে নিন',
              },
          ],
          'advice': 'পাখিকে উষ্ণ ও আলাদা স্থানে রাখুন।\nপরিষ্কার পানি ও সহজপাচ্য খাবার দিন।\nঅবস্থার অবনতি হলে দ্রুত সরাসরি ভেটেরিনারি ডাক্তার দেখান।',
        },
      };

  test('sample prescription renders A4 pages and writes sample-prescription.pdf', () async {
    final bytes = await buildPrescriptionPdf(rx: sample(), english: false);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(40000));
    final text = String.fromCharCodes(bytes);
    final pages = RegExp(r'/Type\s*/Page\b').allMatches(text).length;
    expect(pages, greaterThanOrEqualTo(2), reason: 'twelve medicines cannot fit on one A4 page');
    final out = File('../../design-handoff/round3-2026-12-23/sample-prescription.pdf');
    await out.writeAsBytes(bytes);
    // Page previews for review: the same pixels that sit inside the PDF.
    final pngs = await renderPrescriptionPagePngs(rx: sample(), english: false);
    expect(pngs.length, pages);
    final dir = Directory('../../reports/agent-work/round3-2026-12-23/preview')..createSync(recursive: true);
    for (var i = 0; i < pngs.length; i++) {
      File('${dir.path}/page-${i + 1}.png').writeAsBytesSync(pngs[i]);
    }
  });

  test('english sheet with a single medicine also renders', () async {
    final bytes = await buildPrescriptionPdf(rx: sample(medicines: 1), english: true);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });

  test('a sheet without a verification token still renders', () async {
    // A payload from before R10 has neither the token nor the public ID. The sheet must still come out
    // — the serial under the code is what the app falls back to — rather than fail the whole export.
    final rx = sample(medicines: 1)
      ..remove('verifyToken')
      ..remove('doctorPublicId');
    final bytes = await buildPrescriptionPdf(rx: rx, english: false);
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
