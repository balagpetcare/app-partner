/// Golden screenshots for the account and approval screens A00a–A05.
///
/// The design handoff draws these for a breeding technician, so the fixture answers as a technician applicant: the paper
/// list, the correction note and the missing readiness codes are the technician's. Everything is fixture data with an
/// obvious test name; nothing here is a real applicant.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_onboarding.dart';
import 'package:pranidoctor_partner/features/home/partner_readiness_page.dart';
import 'package:pranidoctor_partner/features/technician/theme/technician_theme.dart';
import 'package:pranidoctor_partner/main.dart';

const _outDir = '../reports/agent-work/ai-technician-2026-12-23/goldens';

/// The technician's papers, as `GET /api/mobile/partner/documents` returns them.
const _roles = [
  {
    'role': 'AI_TECHNICIAN',
    'checklist': [
      {
        'type': 'NID_FRONT',
        'labelBn': 'জাতীয় পরিচয়পত্রের সামনের অংশ',
        'hintBn': 'দুই পাশেই আলো পড়ে এমন জায়গায় ছবি তুলুন।',
        'required': true,
        'state': 'APPROVED',
        'count': 1,
      },
      {
        'type': 'NID_BACK',
        'labelBn': 'জাতীয় পরিচয়পত্রের পেছনের অংশ',
        'hintBn': 'দুই পাশেই আলো পড়ে এমন জায়গায় ছবি তুলুন।',
        'required': true,
        'state': 'PENDING_REVIEW',
        'count': 1,
      },
      {
        'type': 'TRAINING_CERTIFICATE',
        'labelBn': 'প্রশিক্ষণের সনদ',
        'hintBn': 'প্রশিক্ষণ কেন্দ্রের দেওয়া সনদের ছবি দিন।',
        'required': true,
        'state': 'REJECTED',
        'count': 1,
      },
      {
        'type': 'EXPERIENCE_LETTER',
        'labelBn': 'অভিজ্ঞতার প্রত্যয়নপত্র',
        'hintBn': 'যেখানে কাজ করেছেন তার দেওয়া কাগজ।',
        'required': false,
        'state': null,
        'count': 0,
      },
    ],
  },
  {
    'role': 'DOCTOR',
    'checklist': [
      {
        'type': 'NID_FRONT',
        'labelBn': 'জাতীয় পরিচয়পত্রের সামনের অংশ',
        'required': true,
        'state': null,
        'count': 0,
      },
    ],
  },
  {
    'role': 'HEALTH_WORKER',
    'checklist': [
      {
        'type': 'TRAINING_CERTIFICATE',
        'labelBn': 'প্রশিক্ষণের সনদ',
        'required': true,
        'state': null,
        'count': 0,
      },
    ],
  },
];

/// The document rows themselves, as the same route returns them next to the checklist.
const _documents = [
  {
    'type': 'NID_FRONT',
    'fileId': 'file-1',
    'reviewStatus': 'APPROVED',
    'reviewNote': null,
  },
  {
    'type': 'NID_BACK',
    'fileId': 'file-2',
    'reviewStatus': 'PENDING_REVIEW',
    'reviewNote': null,
  },
  {
    'type': 'TRAINING_CERTIFICATE',
    'fileId': 'file-3',
    'reviewStatus': 'REJECTED',
    'reviewNote': 'সনদের ছবিতে নম্বর পড়া যায় না। আলোতে রেখে আবার ছবি তুলুন।',
  },
];

class _TechApplicantApi extends PartnerApi {
  _TechApplicantApi() : super(baseUrl: 'https://partner.test.invalid');

  Json summary = {
    'user': {'id': 'user-1', 'name': 'পরীক্ষা কর্মী'},
    'primaryRole': null,
    'profiles': const [],
  };

  @override
  bool get configured => true;

  @override
  Future<bool> restore() async => false;

  @override
  Future<void> clearSession() async {}

  @override
  Future<Json> auth(String path, Json body) async => summary;

  @override
  Future<Json> telemedRequest(String method, String path, [Json? body]) async =>
      const {};

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/partner/documents')) {
      return {'roles': _roles, 'documents': _documents};
    }
    if (path.endsWith('/partner/apply')) {
      summary = {
        'user': {'id': 'user-1', 'name': 'পরীক্ষা কর্মী'},
        'primaryRole': body?['role'] ?? 'AI_TECHNICIAN',
        'profiles': [
          {
            'role': body?['role'] ?? 'AI_TECHNICIAN',
            'providerStatus': 'PENDING_VERIFICATION',
            'detailStatus': 'NEEDS_CORRECTION',
            'needsCorrection': true,
            'reviewNote': 'প্রশিক্ষণের সনদে প্রতিষ্ঠানের নাম পড়া যায় না। সনদটি আবার তুলুন।',
            'reviewedAt': '2026-12-21T06:00:00.000Z',
          },
        ],
      };
      return summary;
    }
    if (path.endsWith('/partner/me')) return summary;
    return const {};
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final bengali = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await bengali.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  testWidgets('golden A00a to A04', (tester) async {
    final boundary = await _pump(tester, PartnerOnboarding(api: _TechApplicantApi()));
    await _precache(tester, boundary);
    await _shoot(tester, boundary, 'A00a-login');

    final createLink = find.text('নতুন অ্যাকাউন্ট খুলুন');
    await tester.ensureVisible(createLink);
    await tester.tap(createLink);
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'পরীক্ষা কর্মী');
    await tester.enterText(fields.at(1), '01700000000');
    await tester.enterText(fields.at(2), 'applicant@example.test');
    await tester.enterText(fields.at(3), 'Password123');
    await tester.pumpAndSettle();
    await _shoot(tester, boundary, 'A00b-register');

    final createAccount = find.widgetWithText(FilledButton, 'অ্যাকাউন্ট খুলুন');
    await tester.ensureVisible(createAccount);
    await tester.tap(createAccount);
    await tester.pumpAndSettle();

    final apply = find.text('পেশাগত আবেদন');
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final roleCard = find.text('প্রজনন কর্মী').first;
    await tester.ensureVisible(roleCard);
    await tester.pumpAndSettle();
    await tester.tap(roleCard);
    await tester.pumpAndSettle();
    await _shoot(tester, boundary, 'A01-role');

    final applyAsRole = find.text('প্রজনন কর্মী হিসেবে আবেদন');
    await tester.ensureVisible(applyAsRole);
    await tester.pumpAndSettle();
    await tester.tap(applyAsRole);
    await tester.pumpAndSettle();
    await _shoot(tester, boundary, 'A02-role-form');

    final formFields = find.byType(TextFormField);
    await tester.enterText(formFields.at(0), 'পরীক্ষা প্রশিক্ষণ কেন্দ্র');
    await tester.enterText(formFields.at(1), 'TRN-0000');
    await tester.pumpAndSettle();
    final submit = find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.byType(FilledButton),
    );
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    await _shoot(tester, boundary, 'A04-status');

    final documents = find.text('সনদের ছবি আবার দিন');
    await tester.ensureVisible(documents);
    await tester.tap(documents);
    await tester.pumpAndSettle();
    await _shoot(tester, boundary, 'A03-documents');
  });

  testWidgets('golden A05 readiness', (tester) async {
    final boundary = await _pump(
      tester,
      TechnicianTheme(
        english: false,
        child: PartnerReadinessPage(
          english: false,
          missing: const ['AREA', 'SERVICES', 'DOCUMENT:TRAINING_CERTIFICATE'],
          open: (_) {},
        ),
      ),
    );
    await _shoot(tester, boundary, 'A05-readiness');
  });
}

Future<GlobalKey> _pump(WidgetTester tester, Widget home) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final boundary = GlobalKey();
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: const PraniDoctorPartnerApp().theme(Brightness.light),
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return boundary;
}

/// The banner illustration is decoded only when the image stream has a real frame, which needs the async zone a test
/// does not otherwise get.
Future<void> _precache(WidgetTester tester, GlobalKey boundary) async {
  await tester.runAsync(() async {
    await precacheImage(
      AssetImage('assets/brand/illustrations/ai_technician_cattle_service.png'),
      boundary.currentContext!,
    );
  });
  await tester.pumpAndSettle();
}

Future<void> _shoot(WidgetTester tester, GlobalKey boundary, String name) async {
  expect(tester.takeException(), isNull, reason: '$name threw while rendering');
  await tester.runAsync(() async {
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory(_outDir);
    await dir.create(recursive: true);
    await File('${dir.path}/$name-390-light.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
