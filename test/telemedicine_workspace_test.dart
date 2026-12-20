import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/main.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/home/partner_telemedicine.dart';

class WorkspaceApi extends PartnerApi {
  WorkspaceApi({this.failCalls = true});
  final bool failCalls;
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    dynamic file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/calls/incoming')) {
      if (failCalls) throw const ApiFailure('Calls unavailable');
      return {'calls': []};
    }
    if (path.endsWith('/instant/incoming')) {
      return {
        'consultations': [
          {
            'id': 'c1',
            'peerName': 'Farmer',
            'respondBy': DateTime.now()
                .add(const Duration(minutes: 10))
                .toIso8601String(),
          },
        ],
      };
    }
    return {'consultations': []};
  }
}

void main() {
  setUpAll(() async {
    await (FontLoader(
      'NotoSansBengali',
    )..addFont(rootBundle.load('assets/fonts/NotoSansBengali.ttf'))).load();
    var dir = File(Platform.resolvedExecutable).parent;
    while (true) {
      final font = [
        File('${dir.path}/material_fonts/materialicons-regular.otf'),
        File('${dir.path}/artifacts/material_fonts/materialicons-regular.otf'),
      ].where((f) => f.existsSync()).firstOrNull;
      if (font != null) {
        await (FontLoader('MaterialIcons')..addFont(
              Future.value(ByteData.sublistView(await font.readAsBytes())),
            ))
            .load();
        break;
      }
      if (dir.parent.path == dir.path) {
        throw StateError('Material font missing');
      }
      dir = dir.parent;
    }
  });
  for (final width in [320.0, 360.0, 393.0, 720.0]) {
    for (final dark in [false, true]) {
      for (final english in [false, true]) {
        testWidgets('workspace $width dark=$dark english=$english', (
          tester,
        ) async {
          await tester.binding.setSurfaceSize(Size(width, 900));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final key = GlobalKey();
          await tester.pumpWidget(
            MaterialApp(
              theme: const PraniDoctorPartnerApp().theme(
                dark ? Brightness.dark : Brightness.light,
              ),
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(width, 900),
                  textScaler: TextScaler.linear(english ? 1 : 1.3),
                ),
                child: RepaintBoundary(
                  key: key,
                  child: Scaffold(
                    body: PartnerTelemedicine(
                      api: WorkspaceApi(failCalls: false),
                      english: english,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump();
          expect(tester.takeException(), isNull);
          if (Platform.environment['PD_CAPTURE_HUB'] == '1') {
            await tester.runAsync(() async {
              final boundary =
                  key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary;
              final image = await boundary.toImage();
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final file = File(
                '../reports/telemedicine-hub/partner-${width.toInt()}-${dark ? 'dark' : 'light'}-${english ? 'en' : 'bn'}.png',
              );
              await file.create(recursive: true);
              await file.writeAsBytes(data!.buffer.asUint8List());
              image.dispose();
            });
          }
          await tester.pumpWidget(const SizedBox.shrink());
        });
      }
    }
  }
  testWidgets(
    'request and schedule sections work when calling is unavailable',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PartnerTelemedicine(api: WorkspaceApi(), english: true),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Farmer'), findsOneWidget);
      await tester.tap(find.byType(PopupMenuButton<int>));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Schedule'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Edit weekly schedule'), findsOneWidget);
      expect(find.text('Farmer'), findsNothing);
      await tester.tap(find.text('Requests'));
      await tester.pump();
      expect(find.text('Farmer'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
