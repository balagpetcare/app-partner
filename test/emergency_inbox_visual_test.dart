import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/home/partner_telemedicine.dart';
import 'package:pranidoctor_partner/main.dart';

class _Api extends PartnerApi {
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/instant/incoming')) {
      return {
        'consultations': [
          {
            'id': 'c1',
            'peerName': 'রহিম উদ্দিন',
            'intakeAnimalType': 'বিড়াল',
            'intakeProblem': 'খাবার খাচ্ছে না',
            'respondBy': DateTime.now()
                .add(const Duration(minutes: 10))
                .toIso8601String(),
          },
        ],
      };
    }
    if (path.contains('/instant/mine')) return {'consultations': []};
    if (path.endsWith('/calls/incoming')) return {'calls': []};
    throw StateError('Unexpected path $path');
  }
}

File _materialFont() {
  var dir = File(Platform.resolvedExecutable).parent;
  while (true) {
    for (final suffix in [
      'material_fonts/materialicons-regular.otf',
      'artifacts/material_fonts/materialicons-regular.otf',
    ]) {
      final file = File('${dir.path}/$suffix');
      if (file.existsSync()) return file;
    }
    if (dir.parent.path == dir.path) throw StateError('Material font missing');
    dir = dir.parent;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    await (FontLoader('MaterialIcons')..addFont(
          Future.value(
            ByteData.sublistView(await _materialFont().readAsBytes()),
          ),
        ))
        .load();
  });
  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('emergency inbox $width ${brightness.name} $english', (
          tester,
        ) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width.toDouble(), 800);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(brightness),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(english ? 1 : 1.3)),
                child: RepaintBoundary(key: key, child: child!),
              ),
              home: Scaffold(
                body: PartnerTelemedicine(api: _Api(), english: english),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('রহিম উদ্দিন'), findsOneWidget);
          expect(tester.takeException(), isNull);
          if (Platform.environment['PD_CAPTURE_VISUALS'] == '1') {
            await tester.runAsync(() async {
              final boundary =
                  key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage(pixelRatio: 1);
              final bytes = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory('../reports/emergency-ui')
                ..createSync(recursive: true);
              File(
                '${dir.path}/inbox-$width-${brightness.name}-${english ? 'en' : 'bn'}.png',
              ).writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
}
