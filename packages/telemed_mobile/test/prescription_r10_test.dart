import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:telemed_mobile/prescription_scan.dart';
import 'package:telemed_mobile/prescription_verify.dart';

/// R10: the QR a prescription sheet carries is one opaque token, the scan screen accepts it (or a typed
/// serial) and shows only what the server is willing to say, and the "open" action exists only when the
/// server has already decided this account may read the whole record.
const _token = 'Kb3sT9vQm2Lx8NzR4pYd6WfA1cEj7HuS';

class _ApiFailure implements Exception {
  _ApiFailure(this.message);
  final String message;
}

class _Fake {
  _Fake({this.valid = true, this.canOpenFull = false, this.failure});

  final bool valid;
  final bool canOpenFull;
  final String? failure;
  final List<Map<String, dynamic>?> bodies = [];

  Future<Map<String, dynamic>> request(String method, String path, [Map<String, dynamic>? body]) async {
    expect(method, 'POST');
    expect(path, '/api/telemed/prescriptions/verify');
    bodies.add(body);
    if (failure != null) throw _ApiFailure(failure!);
    if (!valid) return {'valid': false, 'reason': 'NOT_FOUND'};
    return {
      'valid': true,
      'serial': 'RX-261222-68614C',
      'version': 2,
      'status': 'SUBMITTED',
      'superseded': false,
      'submittedAt': '2026-12-23T09:20:00.000Z',
      'doctorName': 'ডা. রফিকুল ইসলাম',
      'doctorPublicId': 'PD-D-7K3M9Q',
      'newerVersionExists': true,
      'newerVersion': 3,
      'canOpenFull': canOpenFull,
      'prescriptionId': canOpenFull ? 'rx2' : null,
    };
  }
}

Future<void> _open(WidgetTester tester, _Fake fake) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(393, 900);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MaterialApp(
    home: TelemedPrescriptionScan(request: fake.request, english: false, cameraEnabled: false),
  ));
  await tester.pumpAndSettle();
}

void main() {
  group('QR payload', () {
    test('round-trips a token and carries nothing else', () {
      final payload = prescriptionQrPayload(_token);
      expect(payload, 'PRANIDOCTOR:V1:$_token');
      expect(parsePrescriptionQr(payload), _token);
      // Three fields, and the token is the only variable one: no row id, patient or medicine.
      expect(payload.split(':'), hasLength(3));
    });

    test('rejects anything this product did not print', () {
      expect(parsePrescriptionQr(''), isNull);
      expect(parsePrescriptionQr('RX-261222-68614C'), isNull);
      expect(parsePrescriptionQr('https://pranidoctor.com/rx/$_token'), isNull);
      expect(parsePrescriptionQr('PRANIDOCTOR|$_token'), isNull);
      expect(parsePrescriptionQr('PRANIDOCTOR:V2:$_token'), isNull);
      expect(parsePrescriptionQr('OTHERPRODUCT:V1:$_token'), isNull);
      expect(parsePrescriptionQr('PRANIDOCTOR:V1:short'), isNull);
      expect(parsePrescriptionQr('PRANIDOCTOR:V1:$_token:extra'), isNull);
    });

    test('the printed code never names the row it belongs to', () {
      // The sheet is handed to the owner and photographed, so an internal id in the payload would be a
      // leak, not a bug report waiting to happen.
      const rowId = 'cmxydoa06000lpk8osfcuyub3';
      expect(prescriptionQrPayload(_token), isNot(contains(rowId)));
    });
  });

  group('scan screen', () {
    testWidgets('a typed serial is verified and the summary names the doctor', (tester) async {
      final fake = _Fake();
      await _open(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('scan-serial')), 'rx-261222-68614c');
      await tester.tap(find.byKey(const ValueKey('scan-verify')));
      await tester.pumpAndSettle();

      expect(fake.bodies.single, {'serial': 'RX-261222-68614C'});
      expect(find.text('এই প্রেস্ক্রিপশনটি বৈধ'), findsOneWidget);
      expect(find.text('RX-261222-68614C'), findsOneWidget);
      expect(find.text('ডা. রফিকুল ইসলাম'), findsOneWidget);
      expect(find.text('PD-D-7K3M9Q'), findsOneWidget);
      expect(find.text('2026-12-23'), findsOneWidget);
      // A newer version exists, so the owner is told to stop relying on this sheet.
      expect(find.textContaining('নতুন সংস্করণ'), findsWidgets);
    });

    testWidgets('the open action needs the server to allow it', (tester) async {
      final fake = _Fake(canOpenFull: false);
      await _open(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('scan-serial')), 'RX-261222-68614C');
      await tester.tap(find.byKey(const ValueKey('scan-verify')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('scan-open')), findsNothing);
      expect(find.textContaining('শুধু রোগী, ডাক্তার বা অনুমোদিত কর্মী'), findsOneWidget);
    });

    testWidgets('an allowed owner is offered the full prescription', (tester) async {
      final fake = _Fake(canOpenFull: true);
      await _open(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('scan-serial')), 'RX-261222-68614C');
      await tester.tap(find.byKey(const ValueKey('scan-verify')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('scan-open')), findsOneWidget);
    });

    testWidgets('an unknown serial is reported as unverified', (tester) async {
      final fake = _Fake(valid: false);
      await _open(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('scan-serial')), 'RX-000000-000000');
      await tester.tap(find.byKey(const ValueKey('scan-verify')));
      await tester.pumpAndSettle();

      expect(find.text('যাচাই করা যায়নি'), findsOneWidget);
      expect(find.textContaining('কোনো প্রেস্ক্রিপশন পাওয়া যায়নি'), findsOneWidget);
    });

    testWidgets('an empty serial is refused before the request leaves the phone', (tester) async {
      final fake = _Fake();
      await _open(tester, fake);
      await tester.tap(find.byKey(const ValueKey('scan-verify')));
      await tester.pumpAndSettle();

      expect(fake.bodies, isEmpty);
      expect(find.textContaining('কিউআর কোড স্ক্যান করুন বা নম্বর লিখুন'), findsOneWidget);
    });

    testWidgets('a rate limit from the server is shown in its own words', (tester) async {
      final fake = _Fake(failure: 'অনেকবার চেষ্টা করা হয়েছে। কিছুক্ষণ পরে আবার চেষ্টা করুন।');
      await _open(tester, fake);
      await tester.enterText(find.byKey(const ValueKey('scan-serial')), 'RX-261222-68614C');
      await tester.tap(find.byKey(const ValueKey('scan-verify')));
      await tester.pumpAndSettle();

      expect(find.textContaining('অনেকবার চেষ্টা করা হয়েছে'), findsOneWidget);
    });
  });
}
