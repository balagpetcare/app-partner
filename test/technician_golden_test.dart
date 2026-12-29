/// Golden screenshots for the technician workspace.
///
/// Each case renders one screen at 390 dp wide with the real Noto Sans Bengali font and writes a PNG into
/// `reports/agent-work/ai-technician-2026-12-23/goldens/`. The seven screens the design calls out also render at 320 dp
/// with 1.3× text and in the dark theme. Nothing here talks to a server: the fake supplies one fixed answer per route.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_api.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_errors.dart';
import 'package:pranidoctor_partner/features/technician/data/technician_format.dart';
import 'package:pranidoctor_partner/features/technician/earnings/earnings_page.dart';
import 'package:pranidoctor_partner/features/technician/earnings/monthly_fee_page.dart';
import 'package:pranidoctor_partner/features/technician/followup/followup_page.dart';
import 'package:pranidoctor_partner/features/technician/followup/pregnancy_check_page.dart';
import 'package:pranidoctor_partner/features/technician/home/home_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/chat_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/job_detail_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/jobs_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/record_flow_page.dart';
import 'package:pranidoctor_partner/features/technician/jobs/service_record_page.dart';
import 'package:pranidoctor_partner/features/technician/notifications/notifications_page.dart';
import 'package:pranidoctor_partner/features/technician/profile/area_page.dart';
import 'package:pranidoctor_partner/features/technician/profile/hours_page.dart';
import 'package:pranidoctor_partner/features/technician/profile/profile_page.dart';
import 'package:pranidoctor_partner/features/technician/services/service_editor_page.dart';
import 'package:pranidoctor_partner/features/technician/services/services_page.dart';
import 'package:pranidoctor_partner/features/technician/shell/technician_shell.dart';
import 'package:pranidoctor_partner/features/technician/stock/add_stock_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/bull_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/companies_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/delivery_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/lot_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/stock_page.dart';
import 'package:pranidoctor_partner/features/technician/stock/write_off_page.dart';
import 'package:pranidoctor_partner/features/technician/theme/technician_theme.dart';
import 'package:pranidoctor_partner/features/technician/widgets/technician_forms.dart' show TechnicianRadioCard;
import 'package:pranidoctor_partner/main.dart';

import 'technician_fixtures.dart';
import 'secure_storage_fake.dart';

/// One screen to photograph, and the fake it is photographed against.
class _Case {
  const _Case(
    this.id,
    this.builder, {
    this.failure = FakeFailure.none,
    this.empty = false,
    this.small = false,
    this.advance = 0,
    this.openRequest = false,
    this.tapText,
    this.seedDraft = false,
  });

  final String id;
  final Widget Function(TechnicianApi api, bool english) builder;
  final FakeFailure failure;
  final bool empty;

  /// Also wanted at 320 dp with 1.3× text, and in the dark theme.
  final bool small;

  /// How many steps of the record flow to walk before photographing: 1 lands on B06 (semen), 2 on B07 (money).
  final int advance;

  /// The request being looked at is an open pool request with no farmer name or address.
  final bool openRequest;

  /// Tapped after the first settle, for screens that only exist inside a sheet.
  final String? tapText;

  /// Writes a pending-send draft onto the fake keystore before pumping.
  final bool seedDraft;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('NotoSansBengali')
      ..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  final cases = <_Case>[
    _Case(
      'B01-home',
      (api, english) => TechnicianHomePage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        summary: FakeTechApi().summary,
        openTab: (_) {},
      ),
      small: true,
    ),
    _Case(
      'B02-jobs',
      (api, english) => TechnicianJobsPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'B04-job-detail',
      (api, english) => TechnicianJobDetailPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
      ),
      small: true,
    ),
    _Case(
      'B05-record-flow',
      (api, english) => TechnicianRecordFlowPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
        animalType: 'CATTLE',
        requestedBreed: 'ক্রসব্রিড',
        animalName: 'গরু এক',
        suggestedFee: '1200',
      ),
      small: true,
    ),
    _Case(
      'B06-record-semen',
      (api, english) => TechnicianRecordFlowPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
        animalType: 'CATTLE',
        requestedBreed: 'ক্রসব্রিড',
        animalName: 'গরু এক',
        suggestedFee: '1200',
      ),
      small: true,
      advance: 1,
    ),
    _Case(
      'B07-record-money',
      (api, english) => TechnicianRecordFlowPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
        animalType: 'CATTLE',
        requestedBreed: 'ক্রসব্রিড',
        animalName: 'গরু এক',
        suggestedFee: '1200',
      ),
      small: true,
      advance: 2,
    ),
    _Case(
      'C01-stock',
      (api, english) => TechnicianStockPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
      small: true,
    ),
    _Case(
      'C02-lot',
      (api, english) => TechnicianLotPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        lotId: 'lot-1',
        title: 'ষাঁড় এক (BC-1)',
      ),
    ),
    _Case(
      'C03-delivery',
      (api, english) => TechnicianDeliveryPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        issue: SemenCompanyIssue.fromJson(
          const {
            'issueId': 'issue-1',
            'batchNo': 'B-100',
            'bullCode': 'BC-1',
            'quantityIssued': 10,
            'status': 'IN_TRANSIT',
            'issuedAt': '2026-12-22T04:00:00.000Z',
          },
        ),
      ),
    ),
    _Case(
      'C04-bulls',
      (api, english) => TechnicianBullListPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        lots: [
          SemenStockLot.fromJson(FakeTechApi().lot),
          SemenStockLot.fromJson(FakeTechApi().expiredLot),
        ],
      ),
    ),
    _Case(
      'C06-add-stock',
      (api, english) => TechnicianAddStockPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'C07-companies',
      (api, english) => TechnicianCompaniesPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'C08-write-off',
      (api, english) => TechnicianWriteOffPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        lotId: 'lot-1',
        bullLine: 'ষাঁড় এক (BC-1)',
        onHand: 12,
      ),
    ),
    _Case(
      'D01-services',
      (api, english) => TechnicianServicesPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'D02-service-editor',
      (api, english) => TechnicianServiceEditorPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'D03-area',
      (api, english) => TechnicianAreaPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'D04-hours',
      (api, english) => TechnicianHoursPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'E01-followup',
      (api, english) => TechnicianFollowUpPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
      small: true,
    ),
    _Case(
      'E02-pregnancy-check',
      (api, english) => TechnicianPregnancyCheckPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        item: FollowUpItem.fromJson(FakeTechApi().followUps.first),
      ),
    ),
    _Case(
      'E03-earnings',
      (api, english) => TechnicianEarningsPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
    ),
    _Case(
      'E05-profile',
      (api, english) => TechnicianProfilePage(
        api: api,
        summary: FakeTechApi().summary,
        english: english,
      ),
      small: true,
    ),
    _Case(
      'E06-notifications',
      (api, english) => TechnicianNotificationsPage(
        api: api,
        format: TechnicianFormat(english: english),
        english: english,
      ),
    ),
    _Case(
      'E07-chat',
      (api, english) => TechnicianFarmerChatPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
        title: 'গরু এক',
      ),
    ),
    _Case(
      'B09-record-saved',
      (api, english) => TechnicianRecordSavedPage(
        api: api,
        format: TechnicianFormat(english: english),
        english: english,
        record: TechnicianRecord.fromJson(FakeTechApi().record),
      ),
    ),
    _Case('S02-shell', (api, english) => TechnicianShell(api: api.partner, summary: FakeTechApi().summary, english: english)),
    _Case(
      'S03-empty-stock',
      (api, english) => TechnicianStockPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
      empty: true,
    ),
    _Case(
      'S04-error-jobs',
      (api, english) => TechnicianJobsPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
      failure: FakeFailure.server,
    ),
    _Case(
      'S05-empty-followup',
      (api, english) => TechnicianFollowUpPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
      empty: true,
    ),
    _Case(
      'B03-new-request',
      (api, english) => TechnicianJobDetailPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
      ),
      openRequest: true,
    ),
    _Case(
      'B03b-decline-sheet',
      (api, english) => TechnicianJobDetailPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        requestId: 'req-1',
      ),
      openRequest: true,
      tapText: 'এবার পারছি না',
    ),
    _Case(
      'C05-bull-detail',
      (api, english) => TechnicianBullPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        batch: SemenBullBatch.fromJson(const {
          'id': 'batch-1',
          'batchNo': 'B-100',
          'providerName': 'প্রদানকারী',
          'expiresOn': '2027-06-30',
          'bull': {'code': 'BC-1', 'name': 'ষাঁড় এক'},
        }),
        onHand: 12,
      ),
    ),
    _Case(
      'E04-monthly-fee',
      (api, english) => TechnicianMonthlyFeePage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
        seed: AiEarnings.fromJson(FakeTechApi().earnings),
      ),
    ),
    _Case(
      'S02-unsent-record',
      (api, english) => TechnicianJobsPage(
        api: api,
        format: TechnicianFormat(english: english),
        errors: TechnicianErrors(english: english),
        english: english,
      ),
      seedDraft: true,
    ),
  ];

  for (final entry in cases) {
    testWidgets('golden ${entry.id}', (tester) async {
      for (final variant in [
        (width: 390.0, scale: 1.0, brightness: Brightness.light, suffix: '390-light'),
        if (entry.small)
          (width: 320.0, scale: 1.3, brightness: Brightness.light, suffix: '320-light-13'),
        if (entry.small)
          (width: 390.0, scale: 1.0, brightness: Brightness.dark, suffix: '390-dark'),
      ]) {
        await _paintAndCapture(tester, entry, variant.width, variant.scale, variant.brightness, variant.suffix);
      }
    });
  }
}

Future<void> _paintAndCapture(
  WidgetTester tester,
  _Case entry,
  double width,
  double scale,
  Brightness brightness,
  String suffix,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 844);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final keystore = installFakeSecureStorage();
  if (entry.seedDraft) {
    keystore['tech_draft_tech-1_req-1'] = jsonEncode({
      'requestId': 'req-1',
      'animalName': 'গরু এক',
      'animalType': 'CATTLE',
      'breed': 'ক্রসব্রিড',
      'heat': 'সকাল থেকে বারবার লাফাচ্ছে',
      'note': '',
      'total': '700',
      'payment': 'CASH_PAID',
      'lotId': 'lot-1',
      'strawCount': 3,
      'inseminationAt': '2026-12-23T04:00:00.000Z',
      'pregnancyCheckDate': null,
      'pendingSend': true,
    });
  }
  final boundary = GlobalKey();
  final api = TechnicianApi(
    FakeTechApi(
      failure: entry.failure,
      empty: entry.empty,
      openRequest: entry.openRequest,
    ),
  );
  await tester.pumpWidget(
    RepaintBoundary(
      key: boundary,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: const PraniDoctorPartnerApp().theme(brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        // The shell owns the Scaffold, so a page rendered on its own needs the Material that Scaffold would supply;
        // without it every InkWell and Switch inside the page asserts.
        home: TechnicianTheme(
          english: false,
          child: Material(child: entry.builder(api, false)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 50));
  if (entry.tapText != null) {
    final target = find.text(entry.tapText!);
    await tester.ensureVisible(target);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(target);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }
  if (entry.advance > 0) {
    // Step 1 is the animal, step 2 the semen choice, step 3 the money: walking to the semen step is one tap, and the
    // lot has to be chosen before the flow will move on to the money.
    await tester.tap(find.text('পরের ধাপ'));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    await tester.tap(find.byType(TechnicianRadioCard).first);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    if (entry.advance > 1) {
      await tester.tap(find.text('পরের ধাপ'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }
  }
  expect(tester.takeException(), isNull, reason: '${entry.id} threw while rendering at $suffix');
  await tester.runAsync(() async {
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final dir = Directory('../reports/agent-work/ai-technician-2026-12-23/goldens');
    await dir.create(recursive: true);
    await File('${dir.path}/${entry.id}-$suffix.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}
