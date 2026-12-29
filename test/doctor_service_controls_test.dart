import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pranidoctor_partner/core/network/partner_api.dart';
import 'package:pranidoctor_partner/features/auth/document_preview.dart';
import 'package:pranidoctor_partner/features/auth/partner_workspace.dart';
import 'package:pranidoctor_partner/main.dart';

class _Api extends PartnerApi {
  bool active = true;
  String? changed;
  @override
  Future<Uint8List> documentPreview(String fileId) async => base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/aX8AAAAASUVORK5CYII=',
  );
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (method == 'PATCH') {
      changed = path;
      active = body!['isActive'] as bool;
      return {};
    }
    if (path.endsWith('/services')) {
      return {
        'offerings': [
          {
            'id': 's1',
            'title': 'Cat consultation',
            'mode': 'ONLINE_CONSULTATION',
            'species': ['cat'],
            'approval': 'APPROVED',
            'isActive': active,
          },
          {
            'id': 's2',
            'title': 'Bird visit',
            'mode': 'HOME_VISIT',
            'species': ['bird'],
            'approval': 'PENDING',
            'isActive': false,
          },
          {
            'id': 's3',
            'title': 'Blocked service',
            'mode': 'ONLINE_CONSULTATION',
            'species': ['cat'],
            'approval': 'APPROVED',
            'isActive': false,
            'adminHidden': true,
          },
        ],
      };
    }
    if (path.endsWith('/documents')) {
      return {
        'roles': [
          {
            'role': 'DOCTOR',
            'documents': [
              {
                'id': 'd1',
                'fileId': 'f1',
                'type': 'PET_EXPERIENCE_CERTIFICATE',
                'originalName': 'certificate.png',
                'mimeType': 'image/png',
                'reviewStatus': 'APPROVED',
              },
            ],
          },
        ],
      };
    }
    return {};
  }
}

class _GigApi extends _Api {
  @override
  Future<Json> request(
    String method,
    String path, {
    Json? body,
    PlatformFile? file,
    String? role,
    String? type,
  }) async {
    if (path.endsWith('/services')) {
      return {
        'offerings': [
          {
            'id': 'macaw-gig',
            'title': 'Macaw consultation',
            'mode': 'ONLINE_CONSULTATION',
            'species': ['MACAW'],
            'priceBdt': 2500,
            'approval': 'APPROVED',
            'isActive': true,
            'bookingModes': ['SCHEDULED'],
          },
          {
            'id': 'budgie-gig',
            'title': 'Budgerigar consultation',
            'mode': 'ONLINE_CONSULTATION',
            'species': ['BUDGERIGAR'],
            'priceBdt': 500,
            'approval': 'APPROVED',
            'isActive': true,
            'bookingModes': ['SCHEDULED'],
          },
        ],
        'gigSpecies': [
          {'code': 'MACAW', 'labelBn': 'ম্যাকাও', 'labelEn': 'Macaw'},
          {'code': 'BUDGERIGAR', 'labelBn': 'বাজরিগার', 'labelEn': 'Budgerigar'},
        ],
        'instantPermission': false,
      };
    }
    return super.request(method, path, body: body, file: file, role: role, type: type);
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

  testWidgets('online consultation shows one approved species card per gig fee', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PartnerWorkspace(
          api: _GigApi(),
          english: true,
          role: 'DOCTOR',
          section: 'online_consultation',
          openDocuments: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Macaw'), findsOneWidget);
    expect(find.text('Budgerigar'), findsOneWidget);
    expect(find.text('৳2500'), findsOneWidget);
    expect(find.text('৳500'), findsOneWidget);
  });

  testWidgets('withdraw a service; pending services cannot be enabled', (
    tester,
  ) async {
    final api = _Api();
    await tester.pumpWidget(
      MaterialApp(
        home: PartnerWorkspace(
          api: api,
          english: true,
          role: 'DOCTOR',
          section: 'service_controls',
          openDocuments: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    final switches = find.byType(Switch);
    expect(switches, findsNWidgets(3));
    await tester.tap(switches.first);
    await tester.pumpAndSettle();
    expect(api.changed, endsWith('/services/s1'));
    expect(api.active, false);
    await tester.tap(switches.first);
    await tester.pumpAndSettle();
    expect(api.active, true);
    expect(tester.widget<Switch>(switches.at(1)).onChanged, isNull);
    expect(tester.widget<Switch>(switches.last).onChanged, isNull);
  });

  testWidgets('uploaded image opens in private preview', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PartnerDocumentPreview(
          api: _Api(),
          english: true,
          document: {
            'fileId': 'f1',
            'originalName': 'certificate.png',
            'mimeType': 'image/png',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('certificate.png'), findsOneWidget);
  });

  for (final width in [320, 360, 393, 720]) {
    for (final brightness in Brightness.values) {
      for (final english in [false, true]) {
        testWidgets('service controls $width ${brightness.name} $english', (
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
              home: PartnerWorkspace(
                api: _Api(),
                english: english,
                role: 'DOCTOR',
                section: 'service_controls',
                openDocuments: () {},
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (const bool.fromEnvironment('PD_CAPTURE_VISUALS')) {
            await tester.runAsync(() async {
              final image =
                  await (boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary)
                      .toImage();
              final data = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              final dir = Directory(
                '../reports/partner-service-controls-visual',
              )..createSync(recursive: true);
              File(
                '${dir.path}/controls-$width-${brightness.name}-$english.png',
              ).writeAsBytesSync(data!.buffer.asUint8List());
              image.dispose();
            });
          }
        });
      }
    }
  }
}
