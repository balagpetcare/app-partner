import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/doctor_verification_page.dart';
import 'package:pranidoctor_partner/features/auth/photo_review.dart';
import 'package:pranidoctor_partner/main.dart';
import 'package:telemed_mobile/telemed_mobile.dart' show ImageCropEditor;

class _VerificationApi extends PartnerApi {
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/documents')) {
      return {
        'roles': [
          {
            'role': 'DOCTOR',
            'providerStatus': 'PENDING_VERIFICATION',
            'checklist': [
              {'type': 'NID_FRONT', 'required': true, 'state': 'APPROVED'},
              {'type': 'SELFIE', 'required': true, 'state': 'PENDING_REVIEW'},
              {'type': 'BVC_CERTIFICATE', 'required': true, 'state': 'MISSING'},
            ],
            'documents': [],
          },
        ],
      };
    }
    if (path.endsWith('/services')) {
      return {
        'offerings': [
          {'title': 'গবাদিপশু চিকিৎসা', 'approval': 'PENDING'},
        ],
      };
    }
    return {
      'items': [
        {'status': 'ACTIVE', 'radiusKm': 5},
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
        testWidgets('verification $width ${brightness.name} $english', (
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
                home: DoctorVerificationPage(
                  api: _VerificationApi(),
                  english: english,
                  openDocuments: () {},
                  openSection: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(english ? 'Your verification' : 'আপনার যাচাই'),
            findsOneWidget,
          );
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
              final dir = Directory('../reports/doctor-control-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/verification-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
        testWidgets('crop $width ${brightness.name} $english', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final bytes = await tester.runAsync(() async {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.drawRect(
              const Rect.fromLTWH(0, 0, 800, 600),
              Paint()..color = const Color(0xffbed7d1),
            );
            canvas.drawRect(
              const Rect.fromLTWH(120, 100, 560, 400),
              Paint()..color = const Color(0xfff5edce),
            );
            final picture = recorder.endRecording();
            final image = await picture.toImage(800, 600);
            picture.dispose();
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            return data!.buffer.asUint8List();
          });
          final key = GlobalKey();
          // ImageCropEditor decodes the PNG bytes with the real Skia codec,
          // which needs a genuine event loop turn (not fake-async) to settle
          // — the same reason the PNG encoding above runs inside runAsync.
          await tester.runAsync(() async {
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
                  home: PhotoReview(
                    bytes: bytes!,
                    aspectRatio: 1,
                    english: english,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
          });
          expect(find.byType(ImageCropEditor), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final shot =
                  await (key.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final bytes = await shot.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/doctor-control-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/crop-$width-${brightness.name}-${english ? 'en' : 'bn13'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              shot.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
