import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_area_picker.dart';
import 'package:pranidoctor_partner/main.dart';

Json areaView(String role) => {
  'role': role,
  'roles': ['DOCTOR', 'AI_TECHNICIAN'],
  'limits': {'districts': 5, 'upazilas': role == 'DOCTOR' ? 0 : 4},
  'selected': <Json>[],
  'pending': null,
  'pendingAreas': <Json>[],
  'districts': [
    {'id': 'd1', 'name': 'Dhaka', 'nameBn': 'ঢাকা'},
    {'id': 'd2', 'name': 'Gazipur', 'nameBn': 'গাজীপুর'},
  ],
};

class CoverageApi extends PartnerApi {
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.contains('?role=')) return areaView(path.split('=').last);
    if (path.endsWith('d1')) {
      return {
        'items': [
          {'id': 'u1', 'name': 'Savar', 'nameBn': 'সাভার', 'type': 'UPAZILA'},
        ],
      };
    }
    if (path.endsWith('u1')) {
      return {
        'items': [
          {'id': 'un1', 'name': 'Union', 'nameBn': 'ইউনিয়ন', 'type': 'UNION'},
        ],
      };
    }
    return {'items': []};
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
        testWidgets('coverage picker $width ${brightness.name} $english', (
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
              home: PartnerAreaPicker(
                api: CoverageApi(),
                area: areaView('DOCTOR'),
                english: english,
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
              final dir = Directory('../reports/coverage-visual')
                ..createSync(recursive: true);
              File('${dir.path}/$stage-$width-${brightness.name}-$english.png')
                  .writeAsBytesSync(bytes!.buffer.asUint8List());
              image.dispose();
            });
          }

          expect(find.byType(ExpansionTile), findsNothing);
          await capture('doctor');
          await tester.tap(find.byType(DropdownButton<String>));
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(english ? 'AI technician' : 'এআই টেকনিশিয়ান').last,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(english ? 'Dhaka' : 'ঢাকা'));
          await tester.pumpAndSettle();
          expect(find.text(english ? 'Savar' : 'সাভার'), findsOneWidget);
          await capture('field');
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
