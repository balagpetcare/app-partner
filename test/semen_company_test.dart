import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/semen_company/semen_company_page.dart';
import 'package:pranidoctor_partner/main.dart';

/// Answers every call the semen company page makes, and remembers what it was told.
class SemenFixtureApi extends PartnerApi {
  SemenFixtureApi() : super(baseUrl: 'https://example.invalid');

  final List<String> calls = [];
  Json? lastBody;
  String issueStatus = 'IN_TRANSIT';
  int? confirmed;
  int onHand = 8;
  String? applied;

  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    calls.add('$method $path');
    if (body != null) lastBody = body;

    if (path == '/api/mobile/ai-technician/company-links') {
      return {
        'items': [
          {
            'linkId': 'link-1',
            'organizationNameBn': 'ব্র্যাক সিমেন',
            'organizationNameEn': 'BRAC Semen',
            'status': 'INVITED',
            'invitedAt': '2026-12-19T10:00:00.000Z',
            'internalCode': 'BR-07',
            'acceptedAt': null,
            'endedAt': null,
            'visibility': [
              'semen.usage.view: service date, upazila, breed, bull and batch, straws',
              'semen.technicians.view: your display name and area',
            ],
          },
          {
            'linkId': 'link-2',
            'organizationNameBn': 'এসিআই সিমেন',
            'organizationNameEn': 'ACI Semen',
            'status': 'ACTIVE',
            'invitedAt': '2026-12-01T10:00:00.000Z',
            'internalCode': 'AC-02',
            'acceptedAt': '2026-12-02T10:00:00.000Z',
            'endedAt': null,
            'visibility': <String>[],
          },
        ],
        'pending': 1,
      };
    }

    if (path.startsWith('/api/mobile/ai-technician/joinable-companies')) {
      return {
        'items': [
          {
            'organizationId': 'org-adl',
            'nameBn': 'এডিএল সিমেন',
            'nameEn': 'ADL Semen',
            'shortName': 'ADL',
            'address': 'ঢাকা',
            'linkState': 'NONE',
          },
          {
            'organizationId': 'org-brac',
            'nameBn': 'ব্র্যাক সিমেন',
            'nameEn': 'BRAC Semen',
            'shortName': 'BRAC',
            'address': null,
            'linkState': 'INVITED',
          },
        ],
      };
    }

    if (path == '/api/mobile/ai-technician/company-links/apply') {
      applied = '${body?['organizationId']}';
      return {'linkId': 'link-3', 'status': 'REQUESTED'};
    }

    if (path == '/api/mobile/ai-technician/company-issues') {
      return {
        'items': [
          {
            'issueId': 'issue-1',
            'batchNo': 'BRAC-T-BATCH-1',
            'bullCode': 'BRAC-T-BULL-1',
            'quantityIssued': 10,
            'quantityConfirmed': confirmed,
            'status': issueStatus,
            'issuedAt': '2026-12-20T09:00:00.000Z',
            'confirmedAt': null,
            'disputeReason': confirmed == null ? null : 'counted short',
          },
        ],
        'pending': issueStatus == 'IN_TRANSIT' ? 1 : 0,
      };
    }

    if (path == '/api/mobile/ai-technician/company-stock') {
      return {
        'items': [
          {
            'lotId': 'lot-1',
            'batchNo': 'BRAC-T-BATCH-1',
            'bullCode': 'BRAC-T-BULL-1',
            'expiresOn': '2027-09-30T00:00:00.000Z',
            'onHand': onHand,
            'reserved': 0,
            'used': 0,
            'companyNameBn': 'ব্র্যাক সিমেন',
            'companyNameEn': 'BRAC Semen',
          },
        ],
        'totalOnHand': onHand,
      };
    }

    if (path == '/api/mobile/ai-technician/semen-batches') {
      return {
        'batches': [
          {
            'id': 'batch-1',
            'semenProviderId': 'provider-1',
            'batchNo': 'BRAC-T-BATCH-1',
            'status': 'APPROVED',
            'expiresOn': '2027-09-30T00:00:00.000Z',
            'bull': {'id': 'bull-1', 'code': 'BRAC-T-BULL-1', 'name': 'BRAC bull 1'},
            'providerName': 'ব্র্যাক',
          },
        ],
        'providers': [
          {'id': 'provider-1', 'name': 'ব্র্যাক'},
        ],
      };
    }

    if (path == '/api/mobile/ai-technician/company-issues/issue-1/confirm') {
      confirmed = body?['quantityConfirmed'] as int?;
      issueStatus = confirmed == 10 ? 'CONFIRMED' : 'DISPUTED';
      return {'status': issueStatus, 'quantityConfirmed': confirmed};
    }

    if (path == '/api/mobile/ai-technician/company-stock/lot-1/use') {
      final used = body?['quantity'] as int? ?? 0;
      onHand = onHand - used;
      return {'lotId': 'lot-1', 'movementId': 'mov-1', 'balanceAfter': onHand, 'onHand': onHand, 'used': used};
    }

    throw ApiFailure('unexpected path $path');
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    try {
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    } catch (_) {}
  });

  Widget host(Widget child, Brightness brightness, Size size, {bool english = true}) => MaterialApp(
    theme: const PraniDoctorPartnerApp().theme(brightness),
    home: MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(english ? 1 : 1.3),
      ),
      child: child,
    ),
  );

  for (final width in [320.0, 360.0, 393.0, 720.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final english in [false, true]) {
        final name =
            'semen_company_${width.toInt()}_${brightness.name}_${english ? 'en' : 'bn13'}';
        testWidgets(name, (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            host(
              RepaintBoundary(
                key: boundary,
                child: SemenCompanyPage(
                  api: SemenFixtureApi(),
                  english: english,
                ),
              ),
              brightness,
              Size(width, 900),
              english: english,
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(english ? 'BRAC Semen' : 'ব্র্যাক সিমেন'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('CAPTURE_SEMEN')) {
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await render.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('test/evidence/semen_company');
              await dir.create(recursive: true);
              await File('${dir.path}/$name.png')
                  .writeAsBytes(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }

  testWidgets('accepting an invitation posts accept=true', (tester) async {
    final api = SemenFixtureApi();
    await tester.pumpWidget(
      host(
        SemenCompanyPage(api: api, english: true),
        Brightness.light,
        const Size(393, 900),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('What they will see'), findsOneWidget);

    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(api.calls, contains('POST /api/mobile/ai-technician/company-links/link-1/respond'));
    expect(api.lastBody, {'accept': true});
  });

  testWidgets('a short count needs a reason before it can be confirmed', (tester) async {
    final api = SemenFixtureApi();
    await tester.pumpWidget(
      host(
        SemenCompanyPage(api: api, english: true),
        Brightness.light,
        const Size(393, 900),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deliveries (1)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirm receipt'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '8');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Write why the count is short.'), findsOneWidget);
    expect(api.calls.where((c) => c.contains('/confirm')), isEmpty);

    await tester.enterText(find.byType(TextField).last, 'two straws missing');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(
      api.calls,
      contains('POST /api/mobile/ai-technician/company-issues/issue-1/confirm'),
    );
    expect(api.lastBody, {
      'quantityConfirmed': 8,
      'disputeReason': 'two straws missing',
    });
    // The settled delivery stops offering the button.
    expect(find.text('Confirm receipt'), findsNothing);
  });

  testWidgets('using straws draws from the lot with an idempotency key', (tester) async {
    final api = SemenFixtureApi();
    await tester.pumpWidget(
      host(
        SemenCompanyPage(api: api, english: true),
        Brightness.light,
        const Size(393, 900),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stock'));
    await tester.pumpAndSettle();
    expect(find.textContaining('BRAC Semen'), findsWidgets);

    await tester.tap(find.text('Use straws'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '2');
    await tester.enterText(find.byType(TextField).last, 'AI on cow 42');
    await tester.tap(find.text('Use'));
    await tester.pumpAndSettle();

    expect(
      api.calls,
      contains('POST /api/mobile/ai-technician/company-stock/lot-1/use'),
    );
    expect(api.lastBody?['quantity'], 2);
    expect(api.lastBody?['reason'], 'AI on cow 42');
    expect('${api.lastBody?['idempotencyKey']}'.length, greaterThan(8));
    expect(find.textContaining('on hand 6'), findsOneWidget);
  });

  testWidgets('the catalogue lists the approved bull and batch', (tester) async {
    await tester.pumpWidget(
      host(
        SemenCompanyPage(api: SemenFixtureApi(), english: true),
        Brightness.light,
        const Size(393, 900),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bulls and batches'));
    await tester.pumpAndSettle();
    expect(find.text('BRAC-T-BULL-1 · BRAC-T-BATCH-1'), findsOneWidget);
    expect(find.textContaining('BRAC bull 1'), findsOneWidget);
  });

  testWidgets('a technician applies to a company that is open to applications', (tester) async {
    final api = SemenFixtureApi();
    await tester.pumpWidget(
      host(
        SemenCompanyPage(api: api, english: true),
        Brightness.light,
        const Size(393, 900),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find a company'));
    await tester.pumpAndSettle();
    expect(find.text('ADL Semen'), findsOneWidget);
    // A company that already invited this technician shows its state instead of an Apply button.
    expect(find.text('Apply'), findsOneWidget);

    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'AI in Savar');
    await tester.tap(find.text('Send application'));
    await tester.pumpAndSettle();

    expect(api.calls, contains('POST /api/mobile/ai-technician/company-links/apply'));
    expect(api.lastBody, {'organizationId': 'org-adl', 'note': 'AI in Savar'});
    expect(api.applied, 'org-adl');
  });
}
