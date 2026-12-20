import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/service_media_manager.dart';
import 'package:pranidoctor_partner/main.dart';

class FakeApi extends PartnerApi {
  FakeApi() : super(baseUrl: 'https://example.com');
  @override
  Future<Uint8List> documentPreview(String id) async =>
      File('assets/brand/illustrations/doctor_visit_cow_farm.png')
          .readAsBytesSync();
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    file,
    String? role,
    String? type,
  }) async {
    return {
      'offerings': [offering],
    };
  }
}

const offering = <String, dynamic>{
  'id': 'service1',
  'title': 'গরুর চিকিৎসা',
  'images': [
    {
      'id': 'image1',
      'url': '/api/mobile/uploads/file1',
      'approval': 'APPROVED',
      'isCover': true,
    },
  ],
  'video': {'assetId': 'video1', 'approval': 'PENDING', 'status': 'PROCESSING'},
};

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
        testWidgets('media $width ${brightness.name} $english', (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 1000);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: RepaintBoundary(key: boundary, child: child!),
              ),
              home: ServiceMediaManager(
                api: FakeApi(),
                offering: offering,
                english: english,
              ),
            ),
          );
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          });
          await tester.pump();
          await tester.runAsync(() async {
            await Future<void>.delayed(const Duration(milliseconds: 250));
          });
          await tester.pumpAndSettle();
          expect(
            find.text(english ? 'Image gallery' : 'ছবির গ্যালারি'),
            findsOneWidget,
          );
          expect(find.text(english ? 'Crop' : 'ক্রপ'), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()
                      as RenderRepaintBoundary;
              final image = await render.toImage();
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/service-media-visual')
                ..createSync(recursive: true);
              File('${dir.path}/media-$width-${brightness.name}-$english.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.ensureVisible(
            find.text(english ? 'Remove' : 'সরান').first,
          );
          await tester.tap(find.text(english ? 'Remove' : 'সরান').first);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            find.text(english ? 'Remove image?' : 'ছবি সরাবেন?'),
            findsOneWidget,
          );
        });
      }
    }
  }
}
