import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/main.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/earnings/partner_earnings.dart';

class EarningsFixtureApi extends PartnerApi {
  EarningsFixtureApi() : super(baseUrl: 'https://example.invalid');
  @override
  Future<Json> telemedRequest(
    String method,
    String path, [
    Json? body,
  ]) async => {
    'amounts': {'ELIGIBLE': '1200.00', 'PENDING': '500.00', 'FROZEN': '0.00'},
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
  for (final width in [320.0, 360.0, 393.0, 720.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final english in [false, true]) {
        final name =
            'earnings_${width.toInt()}_${brightness.name}_${english ? 'en' : 'bn13'}';
        testWidgets(name, (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 800);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final boundary = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 800),
                  textScaler: TextScaler.linear(english ? 1 : 1.3),
                ),
                child: RepaintBoundary(
                  key: boundary,
                  child: PartnerEarningsPage(
                    api: EarningsFixtureApi(),
                    english: english,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('৳1200.00'), findsWidgets);
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('CAPTURE_EARNINGS')) {
            await tester.runAsync(() async {
              final render =
                  boundary.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await render.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('test/evidence/earnings');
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
}
