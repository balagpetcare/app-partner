/// The offline draft, end to end: a record that never reached the server is still on the phone, is offered for resend,
/// and is settled against the server before it is sent a second time.
///
/// These run the real `TechnicianDraftStore` against a fake keystore, so the key layout and the owner scoping are part
/// of what is being checked rather than assumed.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_api.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_errors.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_format.dart';
import 'package:pranidoctor_partner/features/technician/jobs/jobs_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/record_flow_page.dart';
import 'package:pranidoctor_partner/features/technician/theme/technician_theme.dart';
import 'package:pranidoctor_partner/main.dart';

import 'secure_storage_fake.dart';
import 'technician_fixtures.dart';

const _owner = 'tech-1';
const _draftKey = 'tech_draft_${_owner}_req-1';

Map<String, dynamic> _draft({bool pendingSend = true}) => {
  'requestId': 'req-1',
  'animalName': 'গরু এক',
  'animalType': 'CATTLE',
  'breed': 'ক্রসব্রিড',
  'heat': 'সকাল থেকে বারবার লাফাচ্ছে',
  'note': 'খামারি বলেছেন আগের বারও একই সময়ে হয়েছিল',
  'total': '৭০০',
  'payment': 'CASH_PAID',
  'lotId': 'lot-1',
  'strawCount': 3,
  'inseminationAt': '2026-12-23T04:00:00.000Z',
  'pregnancyCheckDate': null,
  'pendingSend': pendingSend,
};

Future<void> _pump(WidgetTester tester, Widget home) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: const PraniDoctorPartnerApp().theme(Brightness.light),
      home: TechnicianTheme(english: false, child: Material(child: home)),
    ),
  );
  await tester.pumpAndSettle();
}

Widget _flow(TechnicianApi api) => TechnicianRecordFlowPage(
  api: api,
  format: const TechnicianFormat(english: false),
  errors: const TechnicianErrors(english: false),
  english: false,
  requestId: 'req-1',
  animalType: 'CATTLE',
  requestedBreed: 'ক্রসব্রিড',
  animalName: 'গরু এক',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a draft on the phone is restored, marked unsent and offered '
      'for resend', (tester) async {
    final keystore = installFakeSecureStorage();
    keystore[_draftKey] = jsonEncode(_draft());
    final api = TechnicianApi(FakeTechApi());

    await _pump(tester, _flow(api));

    expect(find.textContaining('পাঠানো বাকি'), findsOneWidget);
    expect(find.text('আবার পাঠান'), findsOneWidget);
    // The note comes back from the keystore, not from the fixture.
    expect(find.text('সকাল থেকে বারবার লাফাচ্ছে'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a settled draft is cleared once the server says the record '
      'landed', (tester) async {
    final keystore = installFakeSecureStorage();
    keystore[_draftKey] = jsonEncode(_draft());
    final api = TechnicianApi(FakeTechApi(detailStatus: 'COMPLETED'));

    await _pump(tester, _flow(api));

    expect(find.text('আবার পাঠান'), findsNothing);
    expect(find.textContaining('পাঠানো বাকি'), findsNothing);
    expect(keystore.containsKey(_draftKey), isFalse);
  });

  testWidgets('a draft belonging to another technician is never shown', (
    tester,
  ) async {
    final keystore = installFakeSecureStorage();
    keystore['tech_draft_someone-else_req-1'] = jsonEncode(_draft());
    final api = TechnicianApi(FakeTechApi());

    await _pump(tester, _flow(api));

    expect(find.text('সকাল থেকে বারবার লাফাচ্ছে'), findsNothing);
    expect(find.text('আবার পাঠান'), findsNothing);
  });

  testWidgets('an edit is written back to the keystore under the same key', (
    tester,
  ) async {
    final keystore = installFakeSecureStorage();
    keystore[_draftKey] = jsonEncode(_draft(pendingSend: false));
    final api = TechnicianApi(FakeTechApi());

    await _pump(tester, _flow(api));
    await tester.enterText(find.byType(TextField).first, 'নতুন লেখা');
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();

    final saved = jsonDecode(keystore[_draftKey]!) as Map<String, dynamic>;
    expect(saved['heat'], 'নতুন লেখা');
    expect(saved['pendingSend'], isFalse);
    expect(keystore.keys.where((key) => key.startsWith('tech_draft_')),
        [_draftKey]);
  });

  testWidgets('the jobs list names the unsent record and opens it for a retry', (
    tester,
  ) async {
    final keystore = installFakeSecureStorage();
    keystore[_draftKey] = jsonEncode(_draft());
    final api = TechnicianApi(FakeTechApi());

    await _pump(
      tester,
      TechnicianJobsPage(
        api: api,
        format: const TechnicianFormat(english: false),
        errors: const TechnicianErrors(english: false),
        english: false,
      ),
    );

    expect(find.text('পাঠানো বাকি ১টি'), findsOneWidget);
    final retry = find.text('আবার পাঠান');
    expect(retry, findsOneWidget);

    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();

    expect(find.byType(TechnicianRecordFlowPage), findsOneWidget);
    expect(find.text('সকাল থেকে বারবার লাফাচ্ছে'), findsOneWidget);
  });
}
