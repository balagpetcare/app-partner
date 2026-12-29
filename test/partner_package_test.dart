import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/packages/partner_package_page.dart';
import 'package:pranidoctor_partner/features/packages/partner_traffic_page.dart';
import 'package:pranidoctor_partner/features/technician/theme/technician_theme.dart';
import 'package:pranidoctor_partner/main.dart';

const _shots = String.fromEnvironment('PACKAGE_SHOTS');

Json _package(String code, String bn, String en, int price, int min, int max, int districts) => {
  'code': code,
  'nameBn': bn,
  'nameEn': en,
  'priceBdt': price,
  'durationMonths': 1,
  'contactsMin': min,
  'contactsMax': max,
  'maxDistricts': districts,
};

Json _invoice(String id, String status, {String type = 'PACKAGE', Json more = const {}}) => {
  'id': id,
  'invoiceNo': 'PP-2612-$id',
  'type': type,
  'status': status,
  'month': type == 'MONTHLY' ? '2026-11' : null,
  'packageNameBn': 'বেসিক প্যাকেজ',
  'packageNameEn': 'Basic package',
  'amountBdt': 1500,
  'overdue': false,
  'createdAt': '2026-12-01T05:00:00Z',
  ...more,
};

class _Server {
  _Server({this.state = 'NONE', this.technician = false, this.invoices = const [], this.accounts = true, this.online = false});

  String state;
  final bool technician;
  List<Json> invoices;
  final bool accounts;
  final bool online;
  String verified = 'DUE';
  bool failing = false;
  bool noVisitors = false;
  final calls = <(String, String, Json?)>[];

  Future<dynamic> call(String method, String path, Json? body) async {
    calls.add((method, path, body));
    if (failing) throw const ApiFailure('সার্ভার বন্ধ', status: 409, code: 'X');
    if (path.contains('/traffic')) return _traffic();
    if (path.endsWith('/pay')) return {'redirectUrl': 'https://pg.eps.com.bd/x', 'returnUrl': 'https://api.example.test/api/telemed/payments/return'};
    if (path.endsWith('/verify')) return {'status': verified};
    if (path.endsWith('/manual')) {
      invoices = [_invoice('i1', 'SUBMITTED', more: {'method': body!['method'], 'trxRef': body['trxRef']})];
      return {'status': 'SUBMITTED'};
    }
    if (method == 'POST') {
      invoices = [_invoice('i1', 'DUE')];
      return {'invoiceId': 'i1'};
    }
    return {
      'doctor': technician
          ? null
          : {
              'state': state,
              'visibleUntil': '2027-01-20T05:00:00Z',
              'graceUntil': '2027-01-23T05:00:00Z',
              'current': state == 'ACTIVE' ? {'code': 'DOCTOR_BASIC'} : null,
              'packages': [
                _package('DOCTOR_BASIC', 'বেসিক প্যাকেজ', 'Basic package', 1500, 10, 15, 2),
                _package('DOCTOR_PLUS', 'প্লাস প্যাকেজ', 'Plus package', 2500, 20, 30, 5),
              ],
            },
      'technician': technician
          ? {
              'state': 'DUE',
              'dueDay': 10,
              'monthlyFeeBdt': 1500,
              'perServiceFeeBdt': 50,
              'perServiceFeePercent': null,
              'waiverTarget': 60,
              'thisMonth': {'monthlyFeeBdt': 1500, 'serviceFeeBdt': 600, 'services': 12, 'waived': false, 'totalBdt': 2100},
            }
          : null,
      'payment': {
        'online': online,
        'manualAccounts': accounts
            ? [
                {'method': 'BKASH', 'number': '01700000000', 'note': 'সেন্ড মানি করুন'},
                {'method': 'NAGAD', 'number': '01800000000', 'note': ''},
              ]
            : [],
      },
      'invoices': invoices,
    };
  }

  Json _traffic() => {
    'kind': technician ? 'AI_TECHNICIAN' : 'DOCTOR',
    'kinds': technician ? ['DOCTOR', 'AI_TECHNICIAN'] : ['DOCTOR'],
    'month': '2026-12',
    'months': ['2026-12', '2026-11', '2026-10'],
    'totals': noVisitors ? <String, int>{} : {'visitors': 1240, 'opened': 312, 'contacted': 58, 'requests': 23, 'views': 3000},
    'previous': {'visitors': 980, 'opened': 250, 'contacted': 41, 'requests': 17, 'views': 2000},
    'daily': [
      for (var day = 1; day <= 28; day++)
        {'date': '2026-12-${'$day'.padLeft(2, '0')}', 'visitors': (day * 37) % 90, 'opened': day, 'requests': day % 3},
    ],
    'areas': [
      {'district': 'গোপালগঞ্জ', 'upazila': 'কোটালীপাড়া', 'visitors': 640, 'opened': 180, 'requests': 14},
      {'district': 'গোপালগঞ্জ', 'upazila': 'টুঙ্গিপাড়া', 'visitors': 410, 'opened': 100, 'requests': 7},
      {'district': null, 'upazila': null, 'visitors': 190, 'opened': 32, 'requests': 2},
    ],
    'requestsLast7Days': 6,
    'expectedPerWeek': {'min': 10, 'max': 15},
  };
}

void main() {
  setUpAll(() async {
    await (FontLoader('NotoSansBengali')..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });

  Future<void> pump(
    WidgetTester tester,
    _Server server, {
    bool traffic = false,
    bool english = false,
    double width = 360,
    double height = 2600,
    double scale = 1,
    Brightness brightness = Brightness.light,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    final api = PartnerApi(baseUrl: 'https://example.invalid', transport: server.call);
    await tester.pumpWidget(
      RepaintBoundary(
        key: const Key('shot'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: const PraniDoctorPartnerApp().theme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: TechnicianTheme(
            english: english,
            child: traffic ? PartnerTrafficPage(api: api, english: english) : PartnerPackagePage(api: api, english: english),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> shoot(WidgetTester tester, String name) async {
    expect(tester.takeException(), isNull);
    if (_shots.isEmpty) return;
    await tester.runAsync(() async {
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(const Key('shot'))).toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  for (final (width, scale, brightness, english) in [
    (320.0, 1.3, Brightness.light, false),
    (360.0, 1.0, Brightness.light, false),
    (393.0, 1.3, Brightness.dark, false),
    (720.0, 1.0, Brightness.light, true),
  ]) {
    final id = '${width.toInt()}_${brightness.name}_${english ? 'en' : 'bn'}';
    testWidgets('screens fit at $id', (tester) async {
      Future<void> view(_Server server, String name, {bool traffic = false}) async {
        await tester.pumpWidget(const SizedBox());
        await pump(tester, server, traffic: traffic, english: english, width: width, scale: scale, brightness: brightness, height: 1900);
        await shoot(tester, '${name}_$id');
      }

      await view(
        _Server(state: 'ACTIVE', invoices: [
          _invoice('i2', 'PAID', more: {'paidAt': '2026-12-20T05:00:00Z', 'method': 'BKASH'}),
        ]),
        'doctor',
      );
      await view(
        _Server(technician: true, invoices: [
          _invoice('i3', 'DUE', type: 'MONTHLY', more: {
            'dueAt': '2027-01-10T18:00:00Z',
            'reviewNote': 'নম্বর মেলেনি',
            'breakdown': {'monthlyFeeBdt': 1500, 'serviceFeeBdt': 600, 'services': 12},
          }),
        ]),
        'technician',
      );
      await tester.tap(find.text(english ? 'Pay now' : 'টাকা দিন'));
      await tester.pumpAndSettle();
      await shoot(tester, 'payment_$id');
      await view(_Server(technician: true), 'traffic', traffic: true);
    });
  }

  testWidgets('a doctor without a package chooses one and sends a transaction number', (tester) async {
    final server = _Server();
    await pump(tester, server);
    expect(find.text('ইউজার অ্যাপের তালিকায় আপনাকে দেখা যাচ্ছে না'), findsOneWidget);
    await tester.tap(find.text('এই প্যাকেজ নিন').last);
    await tester.pumpAndSettle();
    expect(server.calls.any((c) => c.$1 == 'POST' && c.$3?['packageCode'] == 'DOCTOR_PLUS'), isTrue);

    await tester.tap(find.text('ট্রানজেকশন নম্বর পাঠান'));
    await tester.pumpAndSettle();
    expect(find.text('ট্রানজেকশন নম্বর লিখুন।'), findsOneWidget);
    expect(server.calls.where((c) => c.$2.endsWith('/manual')), isEmpty);

    await tester.tap(find.textContaining('নগদ:'));
    await tester.enterText(find.byType(TextField).first, 'AB12CD34');
    await tester.tap(find.text('ট্রানজেকশন নম্বর পাঠান'));
    await tester.pumpAndSettle();
    final sent = server.calls.singleWhere((c) => c.$2.endsWith('/manual'));
    expect(sent.$2, '/api/mobile/partner/package/invoices/i1/manual');
    expect(sent.$3, {'method': 'NAGAD', 'trxRef': 'AB12CD34'});
    expect(find.text('যাচাই চলছে'), findsOneWidget);
    expect(find.text('টাকা দিন'), findsNothing);
  });

  testWidgets('an online payment is believed only after the server confirms it', (tester) async {
    final opened = <Object?>[];
    const channel = MethodChannel('pranidoctor/payment');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      opened.add(call.arguments);
      return 'returned';
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final server = _Server(online: true, accounts: false, invoices: [_invoice('i1', 'DUE')]);
    await pump(tester, server);
    await tester.tap(find.text('টাকা দিন'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('অ্যাপেই টাকা দিন'));
    await tester.pumpAndSettle();
    expect((opened.single! as Map)['apiOrigin'], 'https://api.example.test');
    expect(find.textContaining('পেমেন্ট এখনো নিশ্চিত হয়নি'), findsOneWidget);

    server.verified = 'PAID';
    await tester.tap(find.text('পেমেন্টের খবর নিন'));
    await tester.pumpAndSettle();
    expect(opened, hasLength(1));
    expect(find.text('পেমেন্ট সম্পন্ন হয়েছে।'), findsOneWidget);
  });

  testWidgets('a failed load can be tried again', (tester) async {
    final server = _Server()..failing = true;
    await pump(tester, server);
    server.failing = false;
    await tester.tap(find.text('আবার চেষ্টা করুন'));
    await tester.pumpAndSettle();
    expect(find.text('প্যাকেজ'), findsOneWidget);
  });

  testWidgets('visitor numbers change with the day, the month and the service', (tester) async {
    final server = _Server(technician: true);
    await pump(tester, server, traffic: true);
    expect(find.textContaining('সবচেয়ে বেশি'), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(find.byType(GestureDetector).hitTestable().last) + const Offset(2, 60));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ডাক্তার'));
    await tester.pumpAndSettle();
    expect(server.calls.last.$2, '/api/mobile/partner/traffic?kind=DOCTOR');
    await tester.tap(find.text('ডিসেম্বর ২০২৬'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('নভেম্বর ২০২৬').last);
    await tester.pumpAndSettle();
    expect(server.calls.last.$2, '/api/mobile/partner/traffic?month=2026-11&kind=DOCTOR');
  });

  testWidgets('a month without visitors says so', (tester) async {
    await pump(tester, _Server()..noVisitors = true, traffic: true);
    expect(find.text('এই মাসে এখনো কেউ দেখেননি'), findsOneWidget);
    expect(find.byType(DailyVisitorsChart), findsNothing);
  });
}
