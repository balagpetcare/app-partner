import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding.dart';
import 'package:pranidoctor_partner/main.dart';

class DashboardApi extends PartnerApi {
  @override
  bool get configured => true;
  @override
  Future<bool> restore() async => true;
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/me')) {
      return {
        'user': {'name': 'ডা. রহমান'},
        'primaryRole': 'DOCTOR',
        'profiles': [
          {'role': 'DOCTOR', 'providerStatus': 'ACTIVE'},
        ],
      };
    }
    if (path.endsWith('/dashboard')) {
      return {
        'displayName': 'ডা. রহমান',
        'newJobs': 3,
        'activeJobs': 2,
        'todayPayoutBdt': 1200,
      };
    }
    if (path.endsWith('/availability')) {
      return {'online': false, 'profileActive': true, 'readiness': []};
    }
    if (path.contains('/jobs?')) return {'jobs': [], 'total': 0};
    if (path.endsWith('/notifications')) return {'items': [], 'total': 0};
    if (path.endsWith('/area')) {
      return {
        'selected': [],
        'districts': [
          {'id': 'd1', 'nameBn': 'ঢাকা'},
        ],
      };
    }
    if (path.contains('/bookings?')) {
      return {
        'bookings': [
          {
            'id': 'b1',
            'serviceTitle': 'পোষা প্রাণীর পরামর্শ',
            'customerName': 'রহিম',
            'status': 'PENDING',
            'deliveryMode': 'ONLINE_CONSULTATION',
          },
        ],
      };
    }
    if (path.endsWith('/services')) {
      return {
        'catalog': [
          {
            'id': 'c1',
            'titleBn': 'পোষা প্রাণীর পরামর্শ',
            'category': 'CONSULTATION',
            'species': ['pet'],
          },
          {
            'id': 'c2',
            'titleBn': 'অপারেশন',
            'category': 'SURGERY',
            'species': ['cattle_goat'],
          },
        ],
        'allowedSpecies': ['pet', 'cattle_goat'],
        'offerings': [],
      };
    }
    if (path.endsWith('/public-profile')) {
      return {
        'displayName': 'ডা. রহমান',
        'education': [
          {
            'degree': 'DVM',
            'institute': 'Bangladesh Agricultural University',
            'year': 2020,
          },
        ],
      };
    }
    return {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  });
  for (final width in [320, 360, 393, 600]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets('dashboard $width ${brightness.name} Bengali 1.3', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(width.toDouble(), 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final boundary = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundary,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: PartnerOnboarding(api: DashboardApi()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('আপনার কর্মক্ষেত্র'), findsOneWidget);
        expect(tester.takeException(), isNull);
        Future<void> capture(String screen) async => tester.runAsync(() async {
          final render =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await render.toImage();
          final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
          final dir = Directory('build/qa');
          await dir.create(recursive: true);
          await File(
            '${dir.path}/${screen}_${width}_${brightness.name}_bn13.png',
          ).writeAsBytes(bytes!.buffer.asUint8List());
          image.dispose();
        });
        await capture('dashboard');
        await tester.tap(find.text('প্রোফাইল').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('পেশাগত তথ্য'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capture('profile');
        await tester.tap(find.text('নাম ও বায়ো'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('ডা. রহমান'));
        await tester.pumpAndSettle();
        await capture('profile_edit');
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('সেবা').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('আমার চলমান সেবা'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capture('services');
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('সেবার এলাকা'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('সেবার এলাকা'));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.location_on_outlined));
        await tester.pumpAndSettle();
        expect(find.text('পুরো জেলা'), findsNothing);
        expect(find.byType(ExpansionTile), findsNothing);
        expect(find.byType(Checkbox), findsOneWidget);
        await capture('area_picker');
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('কাজ').last);
        await tester.pumpAndSettle();
        await capture('bookings');
        await tester.tap(find.text('পোষা প্রাণীর পরামর্শ'));
        await tester.pumpAndSettle();
        await capture('booking_detail');
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('ভিডিও').last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await capture('telemedicine');
      });
    }
  }
  testWidgets('dashboard navigation and notifications', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PartnerOnboarding(api: DashboardApi())),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('সেবা').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('আমার চলমান সেবা'));
    await tester.pumpAndSettle();
    expect(find.text('আমার চলমান সেবা'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await tester.pumpAndSettle();
    expect(find.text('কোনো নোটিফিকেশন নেই।'), findsOneWidget);
  });
}
