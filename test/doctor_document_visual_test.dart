import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/partner_document_sections.dart';
import 'package:pranidoctor_partner/main.dart';

class _PreviewApi extends PartnerApi {
  @override
  Future<Uint8List> documentPreview(String fileId) async =>
      File('test/fixtures/sample-certificate.png').readAsBytesSync();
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
        for (final selected in [false, true]) {
          final name =
              'documents-$width-${brightness.name}-${english ? 'en' : 'bn13'}-${selected ? 'capture' : 'list'}';
          testWidgets(name, (tester) async {
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = Size(width.toDouble(), 900);
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final boundary = GlobalKey();
            await tester.pumpWidget(
              RepaintBoundary(
                key: boundary,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: const PraniDoctorPartnerApp().theme(brightness),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                      textScaler: TextScaler.linear(english ? 1 : 1.3),
                    ),
                    child: child!,
                  ),
                  home: Scaffold(
                    appBar: AppBar(
                      title: Text(
                        english ? 'Identity and credentials' : 'পরিচয় ও সনদ',
                      ),
                    ),
                    body: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: PartnerDocumentSections(
                        api: _PreviewApi(),
                        english: english,
                        busy: false,
                        selected: selected ? 'NID_BACK' : null,
                        checklist: const [
                          {
                            'type': 'NID_FRONT',
                            'required': true,
                            'state': 'APPROVED',
                          },
                          {
                            'type': 'NID_BACK',
                            'required': true,
                            'state': 'MISSING',
                          },
                          {
                            'type': 'SELFIE',
                            'required': true,
                            'state': 'PENDING_REVIEW',
                          },
                        ],
                        documents: const [
                          {
                            'type': 'NID_FRONT',
                            'fileId': 'fixture',
                            'reviewStatus': 'APPROVED',
                            'mimeType': 'image/png',
                          },
                        ],
                        select: (_) {},
                        upload: (_) {},
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
              await tester.runAsync(() async {
                final render =
                    boundary.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary;
                final image = await render.toImage();
                final bytes = await image.toByteData(
                  format: ui.ImageByteFormat.png,
                );
                final dir = Directory('../reports/doctor-document-visual')
                  ..createSync(recursive: true);
                File('${dir.path}/$name.png')
                    .writeAsBytesSync(bytes!.buffer.asUint8List());
                image.dispose();
              });
            }
          });
        }
      }
    }
  }
}
