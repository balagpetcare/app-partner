import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/doctor_service_base.dart';
import 'package:pranidoctor_partner/main.dart';
import 'package:file_picker/file_picker.dart';

class _Api extends PartnerApi {
  Json? submitted;
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (method == 'POST') {
      submitted = body;
      return {};
    }
    if (path.endsWith('location-sync')) {
      return {'enabled': false, 'active': true};
    }
    return {
      'items': [
        {
          'id': 'base1',
          'areaId': 'district1',
          'status': 'ACTIVE',
          'radiusKm': 5,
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
        testWidgets('coverage $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 900);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          final api = _Api();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: RepaintBoundary(key: boundary, child: child!),
              ),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: DoctorServiceBaseCard(
                    api: api,
                    english: english,
                    area: {
                      'selected': [
                        {
                          'id': 'district1',
                          'type': 'DISTRICT',
                          'nameBn': 'গোপালগঞ্জ',
                        },
                      ],
                    },
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          Future<void> capture(String stage) async {
            if (!const bool.fromEnvironment('PD_CAPTURE_VISUALS')) return;
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await render.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/home-radius-visual')
                ..createSync(recursive: true);
              File(
                '${dir.path}/partner-$stage-$width-${brightness.name}-$english.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }

          await capture('status');
          final edit = find.text(english ? 'Edit' : 'পরিবর্তন');
          await tester.ensureVisible(edit);
          await tester.tap(edit);
          await tester.pumpAndSettle();
          expect(find.byType(Slider), findsOneWidget);
          expect(find.byType(TextField), findsNothing);
          await capture('form');
          final slider = find.byType(Slider);
          await tester.ensureVisible(slider);
          await tester.tapAt(
            tester.getTopRight(slider) + const Offset(-24, 24),
          );
          final consent = find.byType(CheckboxListTile);
          await tester.ensureVisible(consent);
          await tester.tap(consent);
          await tester.pumpAndSettle();
          final submit = find.text(
            english ? 'Submit for review' : 'যাচাইয়ের জন্য পাঠান',
          );
          await tester.ensureVisible(submit);
          await tester.tap(submit);
          await tester.pumpAndSettle();
          expect(api.submitted?['consent'], true);
          expect(api.submitted?['areaId'], 'district1');
          expect(api.submitted?['baseId'], 'base1');
          expect(api.submitted?['radiusKm'], inInclusiveRange(1, 50));
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
