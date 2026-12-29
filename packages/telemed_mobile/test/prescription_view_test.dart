import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/prescription_care.dart';
import 'package:telemed_mobile/prescription_verify.dart';

/// R6/R10 on the phone side: the view reads as the printed sheet does — serial band, patient card,
/// numbered medicines with the morning/noon/night ledger, advice and follow-up — the timing comes from
/// the additive fields, not from the legacy frequency string, and the header carries the doctor's
/// printed ID and the QR that the printed sheet carries.
class _Fake {
  Future<Map<String, dynamic>> request(String method, String path, [Map<String, dynamic>? body]) async {
    if (path.endsWith('/prescriptions/rx1')) {
      return {
        'id': 'rx1',
        'serial': 'RX-261222-68614C',
        'version': 2,
        'status': 'SUBMITTED',
        'submittedAt': '2026-12-23T09:20:00.000Z',
        'followUpDays': 5,
        'followUpAt': '2026-12-28T09:20:00.000Z',
        'doctorName': 'ডা. রফিকুল ইসলাম',
        'doctorLicense': 'BVC-05231',
        'doctorPublicId': 'PD-D-7K3M9Q',
        'verifyToken': 'Kb3sT9vQm2Lx8NzR4pYd6WfA1cEj7HuS',
        'data': {
          'patient': {'ownerName': 'আব্দুল করিম', 'animalName': 'মিঠু', 'species': 'পোষা পাখি', 'breed': 'ম্যাকাও',
            'sex': 'MALE', 'ageText': '৩ বছর'},
          'vitals': {'weightKg': 0.46, 'temperatureC': 41.2, 'temperatureStatus': 'HIGH'},
          'history': {'complaint': 'খাওয়া কমে গেছে', 'vaccination': [], 'deworming': []},
          'clinicalSigns': <String>[],
          'diagnosis': {'tentative': ['ব্যাকটেরিয়াল এন্টারাইটিস'], 'confirmed': <String>[]},
          'tests': ['বিষ্ঠা পরীক্ষা'],
          'medicines': [
            {'name': 'Moxacil', 'form': 'Pediatric Drops', 'strength': '5 mg/ml', 'generic': 'Amoxicillin',
              'route': 'PO', 'dose': '১ ফোঁটা', 'frequency': '1+0+1', 'morning': 1, 'noon': 0, 'night': 1,
              'durationDays': 5, 'note': 'খাবারের পরে', 'catalogMedicineId': 'c1'},
          ],
          'advice': 'পাখিকে উষ্ণ স্থানে রাখুন।',
        },
      };
    }
    if (path.endsWith('/medicine/c1')) {
      return {'prescriptionRequired': true, 'withdrawalMilkDays': null, 'withdrawalMeatDays': null};
    }
    return <String, dynamic>{};
  }
}

void main() {
  testWidgets('R6: prescription view shows serial, timed medicine card and advice', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(393, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fake = _Fake();
    await tester.pumpWidget(MaterialApp(home: TelemedPrescriptionView(
      request: fake.request, english: false, id: 'rx1')));
    await tester.pumpAndSettle();

    expect(find.text('RX-261222-68614C'), findsOneWidget);
    expect(find.text('ডা. রফিকুল ইসলাম'), findsWidgets);
    expect(find.text('ডাক্তার আইডি: PD-D-7K3M9Q'), findsOneWidget);
    expect(find.textContaining('১. Moxacil'), findsOneWidget);
    expect(find.textContaining('[5 mg/ml]'), findsOneWidget);
    expect(find.text('ড্রপ'), findsOneWidget);
    // The ledger of the app-C design: a used slot is named, an unused one says so — colour is not the
    // only signal, which is what makes the card readable for a colour-blind owner.
    expect(find.text('সকাল'), findsOneWidget);
    expect(find.text('দুপুর · না'), findsOneWidget);
    expect(find.text('রাত'), findsOneWidget);
    // R10: the same opaque payload the printed sheet carries, never the row id.
    final qr = tester.widget<PrescriptionQr>(find.byType(PrescriptionQr));
    expect(qr.data, prescriptionQrPayload('Kb3sT9vQm2Lx8NzR4pYd6WfA1cEj7HuS'));
    expect(qr.data, isNot(contains('rx1')));
    expect(find.textContaining('৫ দিন'), findsWidgets);
    expect(find.textContaining('খাবারের পরে'), findsWidgets);
    await tester.scrollUntilVisible(find.text('পাখিকে উষ্ণ স্থানে রাখুন।'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('পাখিকে উষ্ণ স্থানে রাখুন।'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('৫ দিন পর আবার জানান'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('৫ দিন পর আবার জানান'), findsOneWidget);
  });
}
