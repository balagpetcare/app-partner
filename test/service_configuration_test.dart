import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/features/auth/service_configuration.dart';
import 'package:pranidoctor_partner/main.dart';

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
  const catalog = <String, dynamic>{
    'id': 'catalog1',
    'titleBn': 'অনলাইন পরামর্শ',
    'description': '<p>প্রাথমিক পরামর্শ ও ফলো-আপ</p>',
    'includes': ['পরামর্শ', 'ফলো-আপ'],
    'minPriceBdt': 100,
    'maxPriceBdt': 3000,
    'suggestedDurationMinutes': 30,
  };
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('service setup $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 900);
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
              home: ServiceConfiguration(
                catalog: catalog,
                baseUrl: 'https://example.com',
                english: english,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('অনলাইন পরামর্শ'), findsOneWidget);
          expect(find.byType(TextField), findsNWidgets(4));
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
              final dir = Directory('../reports/service-configuration-visual')
                ..createSync(recursive: true);
              File('${dir.path}/setup-$width-${brightness.name}-$english.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }

  testWidgets('species and booking modes return with catalog identity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<Map<String, dynamic>>(
                  MaterialPageRoute(
                    builder: (_) => ServiceConfiguration(
                      catalog: catalog,
                      baseUrl: 'https://example.com',
                      english: true,
                      species: const {
                        'code': 'MACAW',
                        'labelBn': 'ম্যাকাও',
                        'labelEn': 'Macaw',
                      },
                      instantPermission: true,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save service'));
    await tester.tap(find.text('Save service'));
    await tester.pumpAndSettle();
    expect(result, containsPair('catalogId', 'catalog1'));
    expect(result, containsPair('species', 'MACAW'));
    expect(result, containsPair('bookingModes', ['SCHEDULED']));
  });

  testWidgets('instant call is disabled without permission and enabled with permission', (
    tester,
  ) async {
    Future<void> open(bool permission) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ServiceConfiguration(
            catalog: catalog,
            baseUrl: 'https://example.com',
            english: true,
            instantPermission: permission,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }
    await open(false);
    final disabled = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).last);
    expect(disabled.onChanged, isNull);
    await open(true);
    final enabled = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).last);
    expect(enabled.onChanged, isNotNull);
  });

  testWidgets('customization returns changed fields and catalog identity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, dynamic>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<Map<String, dynamic>>(
                  MaterialPageRoute(
                    builder: (_) => const ServiceConfiguration(
                      catalog: catalog,
                      baseUrl: 'https://example.com',
                      english: true,
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, '500');
    await tester.enterText(find.byType(TextField).at(2), 'My consultation');
    await tester.ensureVisible(find.text('Save service'));
    await tester.tap(find.text('Save service'));
    await tester.pumpAndSettle();
    expect(result, containsPair('catalogId', 'catalog1'));
    expect(result, containsPair('priceBdt', 500));
    expect(result, containsPair('description', 'My consultation'));
    expect(result!.containsKey('includes'), false);
  });
}
