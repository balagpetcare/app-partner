import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/payouts/payout_accounts_page.dart';
import 'package:pranidoctor_partner/features/payouts/payout_format.dart';
import 'package:pranidoctor_partner/features/payouts/payouts_page.dart';

class FakeApi extends PartnerApi {
  FakeApi({this.hasAccount = true});
  final bool hasAccount;
  final List<String> calls = [];
  @override
  bool get configured => true;
  @override
  Future<Json> request(String method, String path, {Json? body, PlatformFile? file, String? role, String? type}) async {
    calls.add('$method $path');
    if (path.endsWith('/otp/request')) return {'phoneHint': '88017•••••678', 'resendAfterSeconds': 60};
    if (path.endsWith('/otp/verify')) {
      if (body?['code'] != '123456') throw const ApiFailure('কোডটি ভুল বা মেয়াদ শেষ হয়ে গেছে।', status: 400, code: 'OTP_INVALID');
      return {'grant': 'g1'};
    }
    if (path.endsWith('/payouts/auto')) {
      if (body?['otpToken'] != 'g1') throw const ApiFailure('code needed', status: 403);
      return {'enabled': body?['enabled']};
    }
    if (path.endsWith('/payouts')) {
      return {
        'autoEnabled': true,
        'minPayoutBdt': 500,
        'nextPayoutAt': '2027-01-05T04:00:00.000Z',
        'nextPayoutPeriod': '2026-12',
        'payableBdt': 17550,
        'thisMonthBdt': 2250,
        'pendingBdt': 1500,
        'heldBdt': 750,
        'hasApprovedAccount': hasAccount,
        'nextBreakdown': {'grossBdt': 24000, 'platformFeeBdt': 4800, 'processingFeeBdt': 1200, 'netBdt': 17550, 'serviceCount': 24},
        'history': [
          {'id': 'a', 'periodKey': '2026-11', 'amountBdt': 14250, 'status': 'PAID', 'method': 'BKASH', 'last4': '5678', 'reference': 'PD-202611-0007', 'paidAt': '2026-12-01T04:00:00.000Z', 'scheduledFor': '2026-12-01T04:00:00.000Z', 'failureReason': null},
          {'id': 'b', 'periodKey': '2026-10', 'amountBdt': 11250, 'status': 'FAILED', 'method': 'NAGAD', 'last4': '3456', 'reference': 'PD-202610-0003', 'paidAt': null, 'scheduledFor': '2026-11-03T04:00:00.000Z', 'failureReason': 'wallet closed'},
        ],
      };
    }
    if (path.endsWith('/payout-accounts')) {
      return {
        'accounts': [
          {'id': 'x', 'method': 'BKASH', 'holderName': 'Test Partner', 'masked': '****5678', 'bankName': null, 'status': 'APPROVED', 'reviewNote': null, 'isDefault': true, 'usableFrom': null},
          {'id': 'y', 'method': 'NAGAD', 'holderName': 'Test Partner', 'masked': '****3456', 'bankName': null, 'status': 'REJECTED', 'reviewNote': 'নাম মেলেনি', 'isDefault': false, 'usableFrom': null},
        ],
      };
    }
    return {};
  }
}

Future<void> show(WidgetTester tester, Widget page, {double width = 360, double scale = 1.3}) async {
  tester.view.physicalSize = Size(width * 3, 800 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(colorSchemeSeed: const Color(0xFF0F766E), useMaterial3: true),
    builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
    home: page,
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('taka and dates read well in Bengali and English', () {
    expect(taka(17550, english: false), '৳১৭,৫৫০');
    expect(taka(17550, english: true), '৳17,550');
    expect(taka(-4800, english: false), '−৳৪,৮০০');
    expect(taka(12.5, english: true), '৳12.50');
    expect(dayMonth('2027-01-05T04:00:00.000Z', english: false, weekday: true), 'মঙ্গলবার ৫ জানুয়ারি');
    expect(dayMonth('2027-01-05T04:00:00.000Z', english: true, weekday: true, year: true), 'Tuesday 5 January 2027');
    expect(monthYear('2026-12', english: false), 'ডিসেম্বর ২০২৬');
    expect(dayMonth('2026-12-31T20:00:00.000Z', english: true), '1 January');
  });

  for (final w in [320.0, 360.0, 393.0]) {
    testWidgets('payouts page fits at ${w}dp with large text', (tester) async {
      await show(tester, PartnerPayoutsPage(api: FakeApi(), english: false), width: w);
      expect(tester.takeException(), isNull);
      expect(find.text('৳১৭,৫৫০'), findsWidgets);
      expect(find.textContaining('মঙ্গলবার ৫ জানুয়ারি'), findsOneWidget);
      expect(find.text('অটো পেআউট'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('পেআউটের ইতিহাস'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('পেআউটের ইতিহাস'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('without an approved account the page asks for one', (tester) async {
    await show(tester, PartnerPayoutsPage(api: FakeApi(hasAccount: false), english: false));
    expect(find.text('অ্যাকাউন্ট যোগ করুন'), findsOneWidget);
  });

  testWidgets('the auto switch saves its change', (tester) async {
    final api = FakeApi();
    await show(tester, PartnerPayoutsPage(api: api, english: false));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /api/mobile/partner/otp/request'));
    expect(api.calls, isNot(contains('PUT /api/mobile/partner/payouts/auto')));

    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text('যাচাই করুন'));
    await tester.pumpAndSettle();
    expect(find.text('কোডটি ভুল বা মেয়াদ শেষ হয়ে গেছে।'), findsOneWidget);
    expect(api.calls, isNot(contains('PUT /api/mobile/partner/payouts/auto')));

    await tester.enterText(find.byType(TextField), '১২৩৪৫৬');
    await tester.tap(find.text('যাচাই করুন'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('PUT /api/mobile/partner/payouts/auto'));
  });

  testWidgets('cancelling the code box changes nothing', (tester) async {
    final api = FakeApi();
    await show(tester, PartnerPayoutsPage(api: api, english: false));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('বাতিল'));
    await tester.pumpAndSettle();
    expect(api.calls, isNot(contains('PUT /api/mobile/partner/payouts/auto')));
  });

  testWidgets('a failed payout explains what to do', (tester) async {
    await show(tester, PartnerPayoutsPage(api: FakeApi(), english: false));
    await tester.scrollUntilVisible(find.text('অক্টোবর ২০২৬'), 300, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(ListView).first, const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('অক্টোবর ২০২৬'));
    await tester.pumpAndSettle();
    expect(find.textContaining('আপনার টাকা নিরাপদে জমা আছে'), findsOneWidget);
  });

  for (final w in [320.0, 393.0]) {
    testWidgets('accounts page fits at ${w}dp', (tester) async {
      await show(tester, PayoutAccountsPage(api: FakeApi(), english: false), width: w);
      expect(tester.takeException(), isNull);
      expect(find.text('যাচাই করা'), findsOneWidget);
      expect(find.textContaining('নাম মেলেনি'), findsOneWidget);
    });
  }
}
