// Visual + layout verification harness for the partner app.
//
// Every variant renders production screens through the production theme and
// asserts no Flutter exception (including RenderFlex overflow) was thrown.
// With --dart-define=CAPTURE_VERIFICATION=true the same runs write PNG evidence.
//
//   flutter test test/verification_evidence_test.dart \
//     --dart-define=CAPTURE_VERIFICATION=true \
//     --dart-define=VERIFICATION_OUT=../reports/agent-work/flutter-verification/screenshots/app-partner
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding.dart';
import 'package:pranidoctor_partner/features/earnings/partner_earnings.dart';
import 'package:pranidoctor_partner/features/home/doctor_schedule.dart';
import 'package:pranidoctor_partner/features/home/partner_readiness_page.dart';
import 'package:pranidoctor_partner/main.dart';

const _captureEnabled = bool.fromEnvironment('CAPTURE_VERIFICATION');
const _outDir = String.fromEnvironment(
  'VERIFICATION_OUT',
  defaultValue:
      '../reports/agent-work/flutter-verification/screenshots/app-partner',
);

const _widths = <double>[320, 360, 393, 720];
const _narrowWidths = <double>[320, 393];

/// Fixture API that answers every contract the rendered journeys touch.
class _FixtureApi extends PartnerApi {
  _FixtureApi({this.restored = false})
    : super(baseUrl: 'https://partner.test.invalid');

  final bool restored;
  Json summary = {
    'user': {'name': 'ডা. রহমান'},
    'profiles': [],
  };

  @override
  bool get configured => true;

  @override
  Future<bool> restore() async => restored;

  @override
  Future<void> clearSession() async {}

  @override
  Future<Json> auth(String path, Json body) async => summary;

  @override
  Future<Json> telemedRequest(String method, String path, [Json? body]) async {
    if (path.contains('/earnings')) {
      return {
        'amounts': {
          'ELIGIBLE': '1200.00',
          'PENDING': '500.00',
          'FROZEN': '0.00',
        },
        'earnings': [
          {
            'amountBdt': '500.00',
            'status': 'PENDING',
            'completedAt': '2026-12-20T08:00:00Z',
          },
          {
            'amountBdt': '1200.00',
            'status': 'ELIGIBLE',
            'completedAt': '2026-12-15T08:00:00Z',
          },
        ],
        'payouts': [
          {'amountBdt': '800.00', 'status': 'PAID', 'month': 11, 'year': 2026},
        ],
        'nextCursor': null,
      };
    }
    return const {};
  }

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
    if (path.endsWith('/apply')) {
      summary = {
        'user': {'name': 'ডা. রহমান'},
        'primaryRole': 'HEALTH_WORKER',
        'profiles': [
          {
            'role': body?['role'] ?? 'HEALTH_WORKER',
            'providerStatus': 'PENDING_VERIFICATION',
          },
        ],
      };
      return summary;
    }
    if (path.endsWith('/dashboard')) {
      return {
        'displayName': 'ডা. রহমান',
        'newJobs': 3,
        'activeJobs': 2,
        'todayPayoutBdt': 1200,
      };
    }
    if (path.contains('/availability')) {
      return {
        'online': false,
        'profileActive': true,
        'readiness': [
          {'role': 'DOCTOR', 'ready': false, 'missing': ['PROFILE', 'AREA']},
        ],
        'schedule': {
          'days': [
            {'day': 0, 'ranges': []},
          ],
          'online': false,
          'emergency': false,
        },
      };
    }
    if (path.contains('/jobs?')) return {'jobs': [], 'total': 0};
    if (path.endsWith('/notifications')) {
      return {
        'items': [
          {
            'title': 'নতুন কাজের অনুরোধ',
            'body': 'একটি নতুন ভিজিট অনুরোধ এসেছে।',
            'readAt': null,
          },
        ],
        'total': 1,
      };
    }
    if (path.endsWith('/area')) {
      return {
        'selected': [],
        'districts': [
          {'id': 'd1', 'nameBn': 'ঢাকা', 'nameEn': 'Dhaka'},
        ],
      };
    }
    if (path.contains('/bookings?')) {
      return {
        'bookings': [
          {
            'id': 'b1',
            'serviceTitle': 'পোষা প্রাণীর পরামর্শ',
            'customerName': 'রহিম উদ্দিন',
            'status': 'PENDING',
            'deliveryMode': 'ONLINE_CONSULTATION',
            'scheduledAt': '2026-12-22T10:00:00Z',
          },
          {
            'id': 'b2',
            'serviceTitle': 'খামার ভিজিট',
            'customerName': 'করিম মিয়া',
            'status': 'ACCEPTED',
            'deliveryMode': 'HOME_VISIT',
          },
        ],
      };
    }
    if (path.endsWith('/services') ||
        path.endsWith('/health-worker/services')) {
      return {
        'catalog': [
          {
            'id': 'c1',
            'titleBn': 'পোষা প্রাণীর পরামর্শ',
            'titleEn': 'Pet consultation',
            'category': 'CONSULTATION',
            'species': ['pet'],
          },
          {
            'id': 'c2',
            'titleBn': 'অপারেশন',
            'titleEn': 'Surgery',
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
        'bio': 'গবাদি পশু ও পোষা প্রাণীর চিকিৎসায় ৮ বছরের অভিজ্ঞতা।',
        'experienceYears': 8,
        'education': [
          {
            'degree': 'DVM',
            'institute': 'Bangladesh Agricultural University',
            'year': 2020,
          },
        ],
      };
    }
    if (path.endsWith('/doctor/pet-track')) {
      return {
        'track': {'status': 'APPROVED'},
        'animals': [
          {'code': 'DOG', 'labelBn': 'কুকুর', 'labelEn': 'Dog'},
          {'code': 'CAT', 'labelBn': 'বিড়াল', 'labelEn': 'Cat'},
        ],
      };
    }
    if (path.endsWith('/documents')) {
      return {
        'roles': [
          {
            'role': 'HEALTH_WORKER',
            'checklist': [
              {
                'type': 'NID_FRONT',
                'labelBn': 'জাতীয় পরিচয়পত্রের সামনের পাশ',
                'labelEn': 'National ID (front)',
                'required': true,
                'state': 'MISSING',
              },
              {
                'type': 'TRAINING_CERTIFICATE',
                'labelBn': 'প্রশিক্ষণ সনদ',
                'labelEn': 'Training certificate',
                'required': true,
                'state': 'APPROVED',
              },
            ],
          },
        ],
      };
    }
    if (path.endsWith('/availability/schedule')) {
      return {
        'days': [
          {'day': 0, 'ranges': []},
        ],
        'online': false,
        'emergency': false,
      };
    }
    return summary;
  }
}

class _Variant {
  const _Variant(this.width, this.brightness, this.language);
  final double width;
  final Brightness brightness;
  final AppLanguage language;

  bool get english => language == AppLanguage.english;
  double get textScale => english ? 1.0 : 1.3;
  String get suffix =>
      '${width.toInt()}_${brightness.name}_${english ? 'en' : 'bn13'}';
}

/// The partner app exposes Bengali and English through a per-screen toggle
/// rather than a locale; keep the variant enum local so both apps read alike.
enum AppLanguage { bengali, english }

final List<_Variant> _fullMatrix = [
  for (final width in _widths)
    for (final brightness in Brightness.values)
      for (final language in AppLanguage.values)
        _Variant(width, brightness, language),
];

final List<_Variant> _narrowMatrix = [
  for (final width in _narrowWidths)
    for (final brightness in Brightness.values)
      for (final language in AppLanguage.values)
        _Variant(width, brightness, language),
];

Future<void> _loadFonts() async {
  final bengali = FontLoader('NotoSansBengali')
    ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
  await bengali.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

Future<void> _capture(
  WidgetTester tester,
  GlobalKey boundary,
  String name,
  _Variant variant,
) async {
  if (!_captureEnabled) return;
  await tester.runAsync(() async {
    final render =
        boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(_outDir);
    await dir.create(recursive: true);
    await File(
      '${dir.path}/${name}_${variant.suffix}.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Future<GlobalKey> _pump(
  WidgetTester tester,
  _Variant variant,
  Widget home, {
  Future<void> Function(BuildContext)? precache,
  double keyboardInset = 0,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(variant.width, 800);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final boundary = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: const PraniDoctorPartnerApp().theme(variant.brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(variant.textScale),
            viewInsets: EdgeInsets.only(bottom: keyboardInset),
          ),
          child: child!,
        ),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (precache != null) {
    await tester.runAsync(() => precache(boundary.currentContext!));
    await tester.pumpAndSettle();
  }
  return boundary;
}

Future<void> _precacheLogos(BuildContext context) async {
  for (final asset in const [
    'assets/brand/logos/app_header_logo.png',
    'assets/brand/app_icons/prani_doctor_app_icon.png',
  ]) {
    await precacheImage(ResizeImage(AssetImage(asset), width: 640), context);
  }
}

String _t(_Variant variant, String bn, String en) =>
    variant.english ? en : bn;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  group('onboarding journey', () {
    for (final variant in _fullMatrix) {
      testWidgets('login to workspace ${variant.suffix}', (tester) async {
        final api = _FixtureApi();
        final boundary = await _pump(
          tester,
          variant,
          PartnerOnboarding(api: api),
          precache: _precacheLogos,
        );
        if (variant.english) {
          await tester.tap(find.text('English'));
          await tester.pumpAndSettle();
        }
        expect(tester.takeException(), isNull, reason: 'login overflow');
        await _capture(tester, boundary, 'login', variant);

        final createLink = find.text(
          _t(variant, 'নতুন অ্যাকাউন্ট খুলুন', 'Create a new account'),
        );
        await tester.ensureVisible(createLink);
        await tester.pumpAndSettle();
        await tester.tap(createLink);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'register overflow');
        await _capture(tester, boundary, 'register', variant);

        final registerSubmit = find.widgetWithText(
          FilledButton,
          _t(variant, 'অ্যাকাউন্ট খুলুন', 'Create account'),
        );
        await tester.ensureVisible(registerSubmit);
        await tester.tap(registerSubmit);
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'register validation overflow',
        );
        await _capture(tester, boundary, 'register_validation', variant);

        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(0), 'ডা. রহমান');
        await tester.enterText(fields.at(1), '01700000000');
        await tester.enterText(fields.at(2), 'test@example.com');
        await tester.enterText(fields.at(3), 'Password123');
        await tester.ensureVisible(registerSubmit);
        await tester.tap(registerSubmit);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'status overflow');
        await _capture(tester, boundary, 'status_empty', variant);

        await tester.tap(
          find.text(_t(variant, 'পেশাগত আবেদন', 'Apply for a role')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'role overflow');
        await _capture(tester, boundary, 'role_select', variant);

        final roleCard = find.text(
          _t(variant, 'প্রাণী স্বাস্থ্যকর্মী', 'Animal Health Worker'),
        );
        await tester.ensureVisible(roleCard);
        await tester.pumpAndSettle();
        await tester.tap(roleCard);
        await tester.pumpAndSettle();
        final roleApply = find.text(
          _t(
            variant,
            'প্রাণী স্বাস্থ্যকর্মী হিসেবে আবেদন',
            'Apply as Animal Health Worker',
          ),
        );
        await tester.ensureVisible(roleApply);
        await tester.pumpAndSettle();
        await tester.tap(roleApply);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'role form overflow');
        await _capture(tester, boundary, 'role_form', variant);

        await tester.enterText(
          find.byType(TextFormField).first,
          'Training certificate',
        );
        // The role form has exactly one primary action; find it structurally so
        // the harness never depends on the copy of a submit button.
        final submit = find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.byType(FilledButton),
        );
        await tester.ensureVisible(submit);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'status pending overflow');
        await _capture(tester, boundary, 'status_pending', variant);

        // The pending application card links to the document checklist.
        final documents = find.text(
          _t(variant, 'ডকুমেন্ট দেখুন', 'View documents'),
        );
        await tester.ensureVisible(documents);
        await tester.tap(documents);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'documents overflow');
        await _capture(tester, boundary, 'documents', variant);
      });
    }
  });

  group('workspace journey', () {
    for (final variant in _narrowMatrix) {
      testWidgets('dashboard to telemedicine ${variant.suffix}', (tester) async {
        final boundary = await _pump(
          tester,
          variant,
          PartnerOnboarding(api: _FixtureApi(restored: true)),
          precache: _precacheLogos,
        );
        if (variant.english) {
          // The dashboard exposes the language switch inside its drawer.
          tester
              .state<ScaffoldState>(find.byType(Scaffold).first)
              .openDrawer();
          await tester.pumpAndSettle();
          await tester.tap(find.text('English'));
          await tester.pumpAndSettle();
        }
        final dashboard = find.text(
          _t(variant, 'আপনার কর্মক্ষেত্র', 'Your workspace'),
        );
        expect(dashboard, findsOneWidget);
        expect(tester.takeException(), isNull, reason: 'dashboard overflow');
        await _capture(tester, boundary, 'dashboard', variant);

        // Pop back to the workspace root however many routes a section pushed.
        Future<void> backToDashboard() async {
          for (var i = 0; i < 4; i++) {
            if (dashboard.evaluate().isNotEmpty) return;
            final back = find.byTooltip('Back');
            if (back.evaluate().isEmpty) return;
            await tester.tap(back.first);
            await tester.pumpAndSettle();
          }
        }

        await tester.tap(find.text(_t(variant, 'প্রোফাইল', 'Profile')).last);
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(_t(variant, 'পেশাগত তথ্য', 'Professional details')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'profile overflow');
        await _capture(tester, boundary, 'profile', variant);
        await backToDashboard();

        await tester.tap(find.text(_t(variant, 'সেবা', 'Services')).last);
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(_t(variant, 'আমার চলমান সেবা', 'My services')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'services overflow');
        await _capture(tester, boundary, 'services', variant);
        await backToDashboard();

        await tester.scrollUntilVisible(
          find.text(_t(variant, 'সেবার এলাকা', 'Service areas')),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text(_t(variant, 'সেবার এলাকা', 'Service areas')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'area picker overflow');
        await _capture(tester, boundary, 'area_picker', variant);
        await backToDashboard();

        await tester.tap(find.text(_t(variant, 'কাজ', 'Jobs')).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'bookings overflow');
        await _capture(tester, boundary, 'bookings', variant);
        await tester.tap(find.text('পোষা প্রাণীর পরামর্শ'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'booking detail overflow');
        await _capture(tester, boundary, 'booking_detail', variant);
        await backToDashboard();

        await tester.tap(find.text(_t(variant, 'ভিডিও', 'Video')).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'telemedicine overflow');
        await _capture(tester, boundary, 'telemedicine', variant);
      });
    }
  });

  group('standalone surfaces', () {
    for (final variant in _narrowMatrix) {
      testWidgets('earnings ${variant.suffix}', (tester) async {
        final boundary = await _pump(
          tester,
          variant,
          PartnerEarningsPage(api: _FixtureApi(), english: variant.english),
        );
        expect(tester.takeException(), isNull, reason: 'earnings overflow');
        await _capture(tester, boundary, 'earnings', variant);
      });

      testWidgets('readiness ${variant.suffix}', (tester) async {
        final boundary = await _pump(
          tester,
          variant,
          Scaffold(
            appBar: AppBar(
              title: Text(_t(variant, 'সেবা চালুর প্রস্তুতি', 'Setup readiness')),
            ),
            body: PartnerReadinessPage(
              english: variant.english,
              missing: const [
                'PROFILE',
                'AREA',
                'SERVICES',
                'VERIFICATION',
                'DOCUMENT:NID_FRONT',
              ],
              open: (_) {},
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: 'readiness overflow');
        await _capture(tester, boundary, 'readiness', variant);
      });

      testWidgets('schedule ${variant.suffix}', (tester) async {
        final boundary = await _pump(
          tester,
          variant,
          DoctorSchedulePage(api: _FixtureApi(), english: variant.english),
        );
        expect(tester.takeException(), isNull, reason: 'schedule overflow');
        await _capture(tester, boundary, 'schedule', variant);
      });
    }
  });

  group('keyboard overlap', () {
    for (final variant in _narrowMatrix) {
      testWidgets('register with keyboard open ${variant.suffix}', (tester) async {
        final boundary = await _pump(
          tester,
          variant,
          PartnerOnboarding(api: _FixtureApi()),
          precache: _precacheLogos,
          keyboardInset: variant.width * 0.42,
        );
        if (variant.english) {
          await tester.tap(find.text('English'));
          await tester.pumpAndSettle();
        }
        final createLink = find.text(
          _t(variant, 'নতুন অ্যাকাউন্ট খুলুন', 'Create a new account'),
        );
        await tester.ensureVisible(createLink);
        await tester.pumpAndSettle();
        await tester.tap(createLink);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'keyboard overflow');
        final submit = find.descendant(
          of: find.byType(SingleChildScrollView),
          matching: find.byType(FilledButton),
        );
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        expect(
          tester.getRect(submit).bottom,
          lessThanOrEqualTo(800 - variant.width * 0.42),
        );
        await _capture(tester, boundary, 'register_keyboard', variant);
      });
    }
  });

  group('accessibility', () {
    for (final variant in [
      const _Variant(320, Brightness.light, AppLanguage.bengali),
      const _Variant(393, Brightness.dark, AppLanguage.english),
    ]) {
      testWidgets('dashboard controls ${variant.suffix}', (tester) async {
        final handle = tester.ensureSemantics();
        await _pump(
          tester,
          variant,
          PartnerOnboarding(api: _FixtureApi(restored: true)),
          precache: _precacheLogos,
        );
        if (variant.english) {
          tester
              .state<ScaffoldState>(find.byType(Scaffold).first)
              .openDrawer();
          await tester.pumpAndSettle();
          await tester.tap(find.text('English'));
          await tester.pumpAndSettle();
        }
        for (final element in find.byType(IconButton).evaluate()) {
          final size = tester.getSize(
            find.byElementPredicate((e) => e == element),
          );
          expect(
            size.height >= 48 || size.width >= 48,
            isTrue,
            reason: 'icon button below 48dp: $size',
          );
          expect(
            ((element.widget as IconButton).tooltip ?? '').isNotEmpty,
            isTrue,
            reason: 'icon button without an accessible label',
          );
        }
        // Every drawer destination is a labelled 48dp+ row.
        tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
        await tester.pumpAndSettle();
        for (final element in find.descendant(
          of: find.byType(Drawer),
          matching: find.byType(ListTile),
        ).evaluate()) {
          expect(
            tester.getSize(find.byElementPredicate((e) => e == element)).height,
            greaterThanOrEqualTo(48),
          );
          expect((element.widget as ListTile).title, isNotNull);
        }
        handle.dispose();
      });
    }
  });
}
