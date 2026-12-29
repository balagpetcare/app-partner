/// Behaviour tests for the technician workspace.
///
/// Each test drives a real screen against a fake that answers the routes the screens call, and asserts what a
/// technician would see or what the app asked the server for. No golden images: those live in
/// `technician_golden_test.dart`.
library;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_api.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_errors.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_format.dart';
import 'package:pranidoctor_partner/features/technician/followup/followup_page.dart';
import 'package:pranidoctor_partner/features/technician/home/home_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/jobs_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/record_flow_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/stock_page.dart';
import 'package:pranidoctor_partner/features/technician/theme/technician_theme.dart';
import 'package:pranidoctor_partner/main.dart';

import 'technician_fixtures.dart';

Future<void> mount(WidgetTester tester, Widget page, {double width = 390, bool english = false}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1400);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: const PraniDoctorPartnerApp().theme(Brightness.light),
      home: TechnicianTheme(english: english, child: Material(child: page)),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 50));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await font.load();
  });

  TechnicianApi client(FakeTechApi fake) => TechnicianApi(fake);

  group('home', () {
    testWidgets('shows the next job and the online switch', (tester) async {
      final fake = FakeTechApi();
      await mount(
        tester,
        TechnicianHomePage(
          api: client(fake),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
          summary: fake.summary,
          openTab: (_) {},
        ),
      );
      expect(find.text('গরু এক'), findsWidgets);
      expect(find.text('আপনি অনলাইনে আছেন'), findsOneWidget);
      expect('GET /api/mobile/ai-technician/dashboard', isIn(fake.calls));
    });

    testWidgets('turning the switch off posts the offline break', (tester) async {
      final fake = FakeTechApi();
      await mount(
        tester,
        TechnicianHomePage(
          api: client(fake),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
          summary: fake.summary,
          openTab: (_) {},
        ),
      );
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(
        fake.calls.where((call) => call.contains('/api/mobile/partner/availability/online')),
        isNotEmpty,
      );
    });

    testWidgets('a server failure shows a retry instead of an empty home', (tester) async {
      final fake = FakeTechApi(failure: FakeFailure.server);
      await mount(
        tester,
        TechnicianHomePage(
          api: client(fake),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
          summary: fake.summary,
          openTab: (_) {},
        ),
      );
      expect(find.text('আবার চেষ্টা করুন'), findsOneWidget);
    });
  });

  group('jobs', () {
    testWidgets('lists a request and carries the server counts on the tabs', (tester) async {
      final fake = FakeTechApi();
      await mount(
        tester,
        TechnicianJobsPage(
          api: client(fake),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
        ),
      );
      expect(find.text('নতুন'), findsWidgets);
      expect(find.text('গরু এক'), findsWidgets);
    });

    testWidgets('an empty tab says so rather than showing a blank list', (tester) async {
      final fake = FakeTechApi(empty: true);
      await mount(
        tester,
        TechnicianJobsPage(
          api: client(fake),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
        ),
      );
      expect(find.text('নতুন কোনো অনুরোধ নেই'), findsOneWidget);
    });

    testWidgets('a failed load offers a retry', (tester) async {
      final fake = FakeTechApi(failure: FakeFailure.server);
      await mount(
        tester,
        TechnicianJobsPage(
          api: client(fake),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
        ),
      );
      expect(find.text('আবার চেষ্টা করুন'), findsWidgets);
    });
  });

  group('record flow', () {
    Widget page(FakeTechApi fake) => TechnicianRecordFlowPage(
      api: client(fake),
      format: const TechnicianFormat(english: false),
      errors: const TechnicianErrors(english: false),
      english: false,
      requestId: 'req-1',
      animalType: 'CATTLE',
      requestedBreed: 'ক্রসব্রিড',
      animalName: 'গরু এক',
      suggestedFee: '1200',
    );

    testWidgets('refuses to move on without a batch', (tester) async {
      await mount(tester, page(FakeTechApi()));
      await tester.tap(find.text('পরের ধাপ'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.tap(find.text('পরের ধাপ'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.text('কোন ব্যাচের স্ট্র ব্যবহার করেছেন বেছে নিন'), findsOneWidget);
      expect(find.text('ধাপ ২/৩: সিমেন'), findsOneWidget);
    });

    testWidgets('refuses to submit without a service note', (tester) async {
      final fake = FakeTechApi();
      await mount(tester, page(fake));
      await tester.tap(find.text('পরের ধাপ'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.tap(find.byType(InkWell).first);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.tap(find.text('পরের ধাপ'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      await tester.tap(find.text('সেবা সম্পন্ন করুন'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(find.text('সেবার নোট লিখুন'), findsOneWidget);
      expect(
        fake.calls.where((call) => call.contains('/complete')),
        isEmpty,
        reason: 'a record without a note must not reach the server',
      );
    });
  });

  group('stock', () {
    testWidgets('says there is no stock instead of drawing an empty table', (tester) async {
      await mount(
        tester,
        TechnicianStockPage(
          api: client(FakeTechApi(empty: true)),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
        ),
      );
      expect(find.text('হাতে মোট'), findsOneWidget);
      expect(find.text('এখনো কোনো স্ট্র নেই।'), findsOneWidget);
    });
  });

  group('follow-up', () {
    testWidgets('lists a record with no pregnancy date in its own group', (tester) async {
      await mount(
        tester,
        TechnicianFollowUpPage(
          api: client(FakeTechApi()),
          format: const TechnicianFormat(english: false),
          errors: const TechnicianErrors(english: false),
          english: false,
        ),
      );
      expect(find.text('গরু এক'), findsWidgets);
    });
  });
}
