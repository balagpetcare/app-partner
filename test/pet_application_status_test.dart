import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/pet_application_status.dart';
import 'package:pranidoctor_partner/main.dart';

class _StatusApi extends PartnerApi {
  bool failDocuments = false;
  @override
  Future<Uint8List> documentPreview(String fileId) async =>
      File('test/fixtures/sample-certificate.png').readAsBytesSync();
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/pet-track')) {
      return {
        'track': {
          'petReviews': {
            'cat': {
              'status': 'PENDING_VERIFICATION',
              'submittedAt': '2026-12-18T10:00:00Z',
              'practiceName': 'City Clinic',
              'practiceType': 'CLINIC',
              'practiceAddress': 'Dhaka',
              'yearsPracticing': 4,
              'experienceSummary': 'Feline clinical experience.',
              'evidenceDocumentIds': ['e'],
            },
          },
        },
      };
    }
    if (failDocuments) throw const ApiFailure('Unavailable');
    return {
      'roles': [
        {
          'role': 'DOCTOR',
          'documents': [
            {
              'id': 'e',
              'fileId': 'file-e',
              'title': 'Certificate',
              'mimeType': 'image/png',
              'reviewStatus': 'APPROVED',
            },
            {'id': 'other', 'fileId': 'file-other', 'title': 'Unrelated'},
          ],
        },
      ],
    };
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
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('status $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final key = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: key,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: const PraniDoctorPartnerApp().theme(brightness),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                  child: child!,
                ),
                home: PetApplicationStatusScreen(
                  api: _StatusApi(),
                  english: english,
                  species: 'cat',
                  label: english ? 'Cat' : 'বিড়াল',
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 300)),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(english ? 'Under review' : 'যাচাই চলছে'),
            findsOneWidget,
          );
          expect(find.text('City Clinic'), findsOneWidget);
          expect(find.text('Unrelated'), findsNothing);
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final image =
                  await (key.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/pet-application-status')
                ..createSync(recursive: true);
              File(
                '${dir.path}/status-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
            await tester.scrollUntilVisible(
              find.text('Certificate'),
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            await tester.runAsync(() async {
              final image =
                  await (key.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/pet-application-status')
                ..createSync(recursive: true);
              File(
                '${dir.path}/evidence-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }
  testWidgets('keeps submitted information when documents fail', (
    tester,
  ) async {
    final api = _StatusApi()..failDocuments = true;
    await tester.pumpWidget(
      MaterialApp(
        home: PetApplicationStatusScreen(
          api: api,
          english: true,
          species: 'cat',
          label: 'Cat',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('City Clinic'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Retry loading documents'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Retry loading documents'), findsOneWidget);
  });
}
